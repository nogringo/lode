import psycopg

from .config import CONTENT_KINDS

ENGAGEMENT = ["reaction", "repost", "zap", "reply", "comment", "quote", "highlight"]

VOLUME = """
SELECT kind, count(*) AS total,
       count(*) FILTER (WHERE created_at > now() - interval '1 day') AS last_24h
FROM events
GROUP BY kind
ORDER BY total DESC
"""

ACTORS = """
WITH per_actor AS (
    SELECT actor, count(*) AS n FROM interactions WHERE type = ANY(%s) GROUP BY actor
)
SELECT count(*),
       count(*) FILTER (WHERE n >= 5),
       count(*) FILTER (WHERE n >= 20),
       count(*) FILTER (WHERE n >= 100)
FROM per_actor
"""

CONTENT = """
WITH received AS (
    SELECT target_id, count(*) AS n FROM interactions
    WHERE type = ANY(%s) AND target_id IS NOT NULL
    GROUP BY target_id
)
SELECT e.kind,
       count(*) AS items,
       count(*) FILTER (WHERE r.n >= 1) AS with_1,
       count(*) FILTER (WHERE r.n >= 5) AS with_5
FROM events e
LEFT JOIN received r ON r.target_id = e.id
WHERE e.kind = ANY(%s)
  AND NOT EXISTS (SELECT 1 FROM interactions i WHERE i.event_id = e.id AND i.type = 'reply')
GROUP BY e.kind
ORDER BY items DESC
"""

SPAM = """
WITH notes AS (
    SELECT pubkey, md5(content) AS h FROM events
    WHERE kind = 1 AND created_at > now() - interval '1 day' AND length(content) >= 20
),
copies AS (SELECT h, count(*) AS n FROM notes GROUP BY h),
authors AS (SELECT pubkey, count(*) AS n FROM notes GROUP BY pubkey)
SELECT (SELECT count(*) FROM notes),
       (SELECT coalesce(sum(n), 0)::bigint FROM copies WHERE n >= 3),
       (SELECT coalesce(sum(n), 0)::bigint FROM authors WHERE n >= 100),
       (SELECT count(*) FROM authors),
       (SELECT count(*) FROM authors a WHERE NOT EXISTS (
           SELECT 1 FROM interactions i WHERE i.target_author = a.pubkey AND i.type = ANY(%s)))
"""

RELAYS = """
WITH copies AS (SELECT event_id, count(*) AS n FROM seen GROUP BY event_id)
SELECT s.relay, count(*) AS events, count(*) FILTER (WHERE c.n = 1) AS only_here
FROM seen s JOIN copies c USING (event_id)
GROUP BY s.relay
ORDER BY events DESC
"""


def report(dsn: str) -> None:
    with psycopg.connect(dsn) as conn:
        print_table("Events per kind", ["kind", "total", "last 24h"], conn.execute(VOLUME).fetchall())

        n1, n5, n20, n100 = conn.execute(ACTORS, [ENGAGEMENT]).fetchone()
        print_table(
            "Pubkeys by number of engagements sent (reactions, reposts, zaps, replies, comments, quotes, highlights)",
            ["at least 1", "at least 5", "at least 20", "at least 100"],
            [(n1, n5, n20, n100)],
        )

        rows = conn.execute(CONTENT, [ENGAGEMENT, CONTENT_KINDS]).fetchall()
        print_table(
            "Top-level content that received engagements (by event id; articles reached by address are missed)",
            ["kind", "items", ">= 1", "share", ">= 5", "share"],
            [(kind, items, w1, _pct(w1, items), w5, _pct(w5, items)) for kind, items, w1, w5 in rows],
        )

        notes, duplicated, heavy, authors, unnoticed = conn.execute(SPAM, [ENGAGEMENT]).fetchone()
        print_table(
            "Spam signals, kind 1 notes of 20+ characters from the last 24 h",
            ["signal", "count", "share"],
            [
                ("notes", notes, ""),
                ("same text posted 3+ times", duplicated, _pct(duplicated, notes)),
                ("authors with 100+ notes", heavy, _pct(heavy, notes)),
                ("authors", authors, ""),
                ("authors who received no engagement", unnoticed, _pct(unnoticed, authors)),
            ],
        )

        print_table("Relays", ["relay", "events", "only here"], conn.execute(RELAYS).fetchall())


def _pct(part: int, whole: int) -> str:
    return f"{100 * part / whole:.1f}%" if whole else "n/a"


def print_table(title: str, headers: list[str], rows: list[tuple]) -> None:
    cells = [headers] + [[f"{v:,}" if isinstance(v, int) else str(v) for v in row] for row in rows]
    widths = [max(len(row[i]) for row in cells) for i in range(len(headers))]
    print(f"\n{title}")
    for row in cells:
        print("  " + "  ".join(cell.rjust(width) for cell, width in zip(row, widths)))
