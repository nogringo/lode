import argparse
import asyncio
import logging

import numpy as np

from . import config, dataset, embed, ingest, lists, stats
from .evaluate import POOLS, Settings, evaluate, summary

HIT_AT = 10


def main() -> None:
    parser = argparse.ArgumentParser(prog="lode")
    commands = parser.add_subparsers(dest="command", required=True)

    ingest_cmd = commands.add_parser("ingest", help="collect content and interactions from relays, live and back in time")
    ingest_cmd.add_argument("--days", type=float, default=1, help="how far back to backfill (default: 1)")
    ingest_cmd.add_argument(
        "--relay", action="append", dest="relays", metavar="URL", help="relay to read, repeatable (default: config.RELAYS)"
    )
    commands.add_parser("lists", help="fetch the latest profile and lists of everyone who engaged")
    commands.add_parser("stats", help="print what the collected data looks like")

    embed_cmd = commands.add_parser("embed", help="embed the text of content that has no embedding yet")
    embed_cmd.add_argument("--batch-size", type=int, default=256, help="texts per model call")
    embed_cmd.add_argument("--limit", type=int, help="stop after this many items per phase")
    embed_cmd.add_argument("--engaged-only", action="store_true", help="only items someone engaged with")

    defaults = Settings()
    eval_cmd = commands.add_parser("evaluate", help="replay the last days and score every ranker offline")
    eval_cmd.add_argument("--test-days", type=float, default=defaults.test_days, help="days replayed as the test")
    eval_cmd.add_argument("--window-days", type=float, default=defaults.window_days, help="age of the candidates")
    eval_cmd.add_argument("--negatives", type=int, default=defaults.negatives, help="items hiding each positive")
    eval_cmd.add_argument("--cases", type=int, default=defaults.cases, help="engagements to replay")
    eval_cmd.add_argument("--per-user", type=int, default=defaults.per_user, help="cases per user at most")
    eval_cmd.add_argument("--seed", type=int, default=defaults.seed)
    eval_cmd.add_argument("--fit-days", type=float, default=defaults.fit_days, help="days before the test to learn from")
    eval_cmd.add_argument("--fit-cases", type=int, default=defaults.fit_cases, help="engagements to learn from, 0 to skip")
    eval_cmd.add_argument("--fit-negatives", type=int, default=defaults.fit_negatives, help="items beside each one")

    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s", datefmt="%H:%M:%S")

    if args.command == "ingest":
        try:
            asyncio.run(
                ingest.run(
                    config.DATABASE_URL,
                    args.relays or config.RELAYS,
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
    elif args.command == "stats":
        stats.report(config.DATABASE_URL)
    else:
        settings = Settings(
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
        fit_days = settings.fit_days if settings.fit_cases else 0
        recent = int((settings.test_days + fit_days + settings.window_days) * 86400)
        ds = dataset.load(config.DATABASE_URL, config.CONTENT_KINDS, recent)
        logging.info("%d items, %d engagements, %d follow lists", ds.n_items, len(ds.eng_ts), np.count_nonzero(np.diff(ds.follows.indptr)))
        result = evaluate(ds, settings)
        for name, pool in POOLS.items():
            headers, hits, mrr = summary(result, name, HIT_AT)
            print(f"\n== Negatives: {pool.description} ==")
            stats.print_table(f"Hit rate: the engaged item in the top {HIT_AT} of {settings.negatives + 1:,}", headers, hits)
            stats.print_table("Mean reciprocal rank", headers, mrr)
