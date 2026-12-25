import argparse
import asyncio
import logging

import numpy as np

from . import config, dataset, embed, ingest, lists, people, stats, texts
from .evaluate import POOLS, Settings, evaluate, evaluate_retrieval, retrieval_summary, summary

HIT_AT = 10


def main() -> None:
    parser = argparse.ArgumentParser(prog="lode")
    commands = parser.add_subparsers(dest="command", required=True)

    ingest_cmd = commands.add_parser("ingest", help="collect what the allowlist and its halo publish, now and back in time")
    ingest_cmd.add_argument("--days", type=float, default=1, help="how far back to backfill (default: 1)")
    ingest_cmd.add_argument(
        "--relay", action="append", dest="relays", metavar="URL", help="relay to read, repeatable (default: config.RELAYS)"
    )
    commands.add_parser("lists", help="fetch the latest profile and lists of everyone who engaged")
    commands.add_parser("stats", help="print what the collected data looks like")
    commands.add_parser("texts", help="read the language, look-alike letters and link of content not read yet")

    embed_cmd = commands.add_parser("embed", help="embed the text of content that has no embedding yet")
    embed_cmd.add_argument("--batch-size", type=int, default=embed.BATCH_SIZE, help="texts per model call")
    embed_cmd.add_argument("--limit", type=int, help="stop after this many items per phase")
    embed_cmd.add_argument("--engaged-only", action="store_true", help="only items someone engaged with")

    eval_cmd = commands.add_parser("evaluate", help="replay the last days and score every ranker offline")
    _add_settings(eval_cmd, cases=Settings.cases)
    recall_cmd = commands.add_parser("recall", help="replay the last days through the feed server's preselection")
    _add_settings(recall_cmd, cases=2000)

    serve_cmd = commands.add_parser("serve", help="serve the feed over HTTP")
    serve_cmd.add_argument("--host", default="127.0.0.1")
    serve_cmd.add_argument("--port", type=int, default=8000)
    serve_cmd.add_argument("--refresh-minutes", type=float, default=15, help="how often to rebuild the snapshot")
    for command in (eval_cmd, recall_cmd, serve_cmd):
        command.add_argument("--embeddings", action="store_true", help="also rank by what texts say, from their embeddings")

    args = parser.parse_args()
    embeds = args.command == "embed" or args.command == "serve" and args.embeddings
    if embeds and not embed.is_installed():
        parser.error("embeddings are not installed: run `uv sync --extra embeddings`")
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s", datefmt="%H:%M:%S")

    if args.command == "ingest":
        try:
            asyncio.run(
                ingest.run(
                    config.DATABASE_URL,
                    args.relays or config.RELAYS,
                    people.load(config.ALLOWLIST_URL, config.HALO_URL),
                    config.KINDS,
                    args.days,
                    config.CONTENT_KINDS,
                    config.CONTENT_PER_AUTHOR_PER_DAY,
                )
            )
        except KeyboardInterrupt:
            pass
    elif args.command == "lists":
        asyncio.run(lists.run(config.DATABASE_URL, config.LIST_RELAYS, config.LIST_KINDS))
    elif args.command == "embed":
        embed.run(config.DATABASE_URL, config.CONTENT_KINDS, args.batch_size, args.limit, args.engaged_only)
    elif args.command == "texts":
        texts.run(config.DATABASE_URL, config.CONTENT_KINDS)
    elif args.command == "stats":
        stats.report(config.DATABASE_URL)
    elif args.command == "serve":
        _serve(args)
    elif args.command == "recall":
        settings = _settings(args)
        ds = _load(settings, args.embeddings)
        cases = evaluate_retrieval(ds, settings)
        headers, rows = retrieval_summary(cases)
        stats.print_table("Engaged items each source preselects, and where the trees rank them among all candidates", headers, rows)
    else:
        settings = _settings(args)
        ds = _load(settings, args.embeddings)
        result = evaluate(ds, settings)
        for name, pool in POOLS.items():
            headers, hits, mrr = summary(result, name, HIT_AT)
            print(f"\n== Negatives: {pool.description} ==")
            stats.print_table(f"Hit rate: the engaged item in the top {HIT_AT} of {settings.negatives + 1:,}", headers, hits)
            stats.print_table("Mean reciprocal rank", headers, mrr)


def _add_settings(command: argparse.ArgumentParser, cases: int) -> None:
    defaults = Settings()
    command.add_argument("--test-days", type=float, default=defaults.test_days, help="days replayed as the test")
    command.add_argument("--window-days", type=float, default=defaults.window_days, help="age of the candidates")
    command.add_argument("--negatives", type=int, default=defaults.negatives, help="items hiding each positive")
    command.add_argument("--cases", type=int, default=cases, help="engagements to replay")
    command.add_argument("--per-user", type=int, default=defaults.per_user, help="cases per user at most")
    command.add_argument("--seed", type=int, default=defaults.seed)
    command.add_argument("--fit-days", type=float, default=defaults.fit_days, help="days before the test to learn from")
    command.add_argument("--fit-cases", type=int, default=defaults.fit_cases, help="engagements to learn from, 0 to skip")
    command.add_argument("--fit-negatives", type=int, default=defaults.fit_negatives, help="items beside each one")


def _settings(args: argparse.Namespace) -> Settings:
    return Settings(
        test_days=args.test_days,
        window_days=args.window_days,
        negatives=args.negatives,
        cases=args.cases,
        per_user=args.per_user,
        seed=args.seed,
        fit_days=args.fit_days,
        fit_cases=args.fit_cases,
        fit_negatives=args.fit_negatives,
    )


def _load(settings: Settings, embeddings: bool) -> dataset.Dataset:
    fit_days = settings.fit_days if settings.fit_cases else 0
    recent = int((settings.test_days + fit_days + settings.window_days) * 86400)
    ds = dataset.load(config.DATABASE_URL, config.CONTENT_KINDS, recent, embeddings=embeddings)
    follow_lists = np.count_nonzero(np.diff(ds.follows.indptr))
    logging.info("%d items, %d engagements, %d follow lists", ds.n_items, len(ds.eng_ts), follow_lists)
    return ds


def _serve(args: argparse.Namespace) -> None:
    import uvicorn
    from psycopg_pool import ConnectionPool

    from . import feed, server

    pool = ConnectionPool(config.DATABASE_URL, min_size=1, max_size=10, kwargs={"autocommit": True})
    app = server.create_app(
        lambda: feed.build(config.DATABASE_URL, config.CONTENT_KINDS, Settings(), embeddings=args.embeddings),
        server.Store(pool),
        config.PUBLIC_URL,
        args.refresh_minutes * 60,
    )
    try:
        uvicorn.run(app, host=args.host, port=args.port)
    finally:
        pool.close()
