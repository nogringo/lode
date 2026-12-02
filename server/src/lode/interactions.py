import json
from dataclasses import dataclass

from .nostr import is_hex64


@dataclass(frozen=True)
class Interaction:
    type: str
    actor: str
    target_id: str | None = None
    target_address: str | None = None
    target_author: str | None = None
    amount_msat: int | None = None


def extract(event: dict) -> list[Interaction]:
    handler = _HANDLERS.get(event["kind"])
    return handler(event) if handler else []


def _all(tags, name):
    return [t for t in tags if len(t) > 1 and t[0] == name]


def _first(tags, name):
    found = _all(tags, name)
    return found[0][1] if found else None


def _last(tags, name):
    found = _all(tags, name)
    return found[-1][1] if found else None


def _hex(value):
    return value if is_hex64(value) else None


def _reaction(event):
    tags = event["tags"]
    target_id, address = _hex(_last(tags, "e")), _last(tags, "a")
    if not target_id and not address:
        return []
    type_ = "dislike" if event["content"] == "-" else "reaction"
    return [Interaction(type_, event["pubkey"], target_id, address, _hex(_last(tags, "p")))]


def _repost(event):
    tags = event["tags"]
    target_id, address = _hex(_first(tags, "e")), _first(tags, "a")
    if not target_id and not address:
        return []
    return [Interaction("repost", event["pubkey"], target_id, address, _hex(_first(tags, "p")))]


def _zap(event):
    tags = event["tags"]
    request = _zap_request(_first(tags, "description"))
    sender = _hex(_first(tags, "P")) or _hex(request.get("pubkey"))
    recipient = _hex(_first(tags, "p"))
    if not sender or not recipient:
        return []
    return [
        Interaction(
            "zap",
            sender,
            _hex(_first(tags, "e")),
            _first(tags, "a"),
            recipient,
            _requested_amount(request),
        )
    ]


def _zap_request(description):
    if not description:
        return {}
    try:
        request = json.loads(description)
    except ValueError:
        return {}
    return request if isinstance(request, dict) else {}


def _requested_amount(request):
    # The bolt11 invoice is authoritative; the request's amount tag is good enough to rank.
    tags = request.get("tags")
    if not isinstance(tags, list):
        return None
    for t in tags:
        if isinstance(t, list) and len(t) > 1 and t[0] == "amount":
            try:
                amount = int(t[1])
            except (TypeError, ValueError):
                return None
            return amount if 0 < amount < 2**63 else None
    return None


def _note(event):
    out = []
    parent = _reply_parent(event["tags"])
    if parent:
        author = _hex(parent[4]) if len(parent) > 4 else None
        out.append(Interaction("reply", event["pubkey"], parent[1], target_author=author))
    return out + _quotes(event)


def _reply_parent(tags):
    """NIP-10: marked tags first, then the deprecated positional scheme."""
    e_tags = [t for t in _all(tags, "e") if is_hex64(t[1])]
    marked = {t[3]: t for t in e_tags if len(t) > 3 and t[3] in ("root", "reply")}
    if marked:
        return marked.get("reply") or marked.get("root")
    unmarked = [t for t in e_tags if len(t) < 4 or t[3] == ""]
    return unmarked[-1] if unmarked else None


def _quotes(event):
    out = []
    for t in _all(event["tags"], "q"):
        target_id = _hex(t[1])
        address = None if target_id or ":" not in t[1] else t[1]
        if target_id or address:
            author = _hex(t[3]) if len(t) > 3 else None
            out.append(Interaction("quote", event["pubkey"], target_id, address, author))
    return out


def _comment(event):
    tags = event["tags"]
    target_id, address = _hex(_first(tags, "e")), _first(tags, "a")
    out = []
    if target_id or address:
        out.append(Interaction("comment", event["pubkey"], target_id, address, _hex(_first(tags, "p"))))
    return out + _quotes(event)


def _highlight(event):
    tags = event["tags"]
    target_id, address = _hex(_first(tags, "e")), _first(tags, "a")
    if not target_id and not address:
        return []
    p_tags = _all(tags, "p")
    author = next((t[1] for t in p_tags if len(t) > 3 and t[3] == "author"), p_tags[0][1] if p_tags else None)
    return [Interaction("highlight", event["pubkey"], target_id, address, _hex(author))]


def _report(event):
    tags = event["tags"]
    target_id, author = _hex(_first(tags, "e")), _hex(_first(tags, "p"))
    if not target_id and not author:
        return []
    return [Interaction("report", event["pubkey"], target_id, None, author)]


_HANDLERS = {
    1: _note,
    6: _repost,
    7: _reaction,
    16: _repost,
    1111: _comment,
    1984: _report,
    9735: _zap,
    9802: _highlight,
}
