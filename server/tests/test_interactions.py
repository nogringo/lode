import json

from lode.interactions import Interaction, extract

A, B, C = "a" * 64, "b" * 64, "c" * 64
ACTOR, SENDER = "d" * 64, "e" * 64
ARTICLE = f"30023:{C}:slug"


def event(kind, tags, content=""):
    return {"kind": kind, "pubkey": ACTOR, "tags": tags, "content": content}


def test_reaction_targets_last_e_and_last_p():
    assert extract(event(7, [["e", A], ["e", B], ["p", A], ["p", C]], "+")) == [
        Interaction("reaction", ACTOR, B, None, C)
    ]


def test_minus_reaction_is_a_dislike():
    assert extract(event(7, [["e", A], ["p", C]], "-")) == [Interaction("dislike", ACTOR, A, None, C)]


def test_reaction_without_target_is_ignored():
    assert extract(event(7, [["p", C]], "+")) == []
    assert extract(event(7, [["e", "not-an-id"]], "+")) == []


def test_repost_of_an_article_uses_its_address():
    assert extract(event(16, [["a", ARTICLE], ["p", C]])) == [Interaction("repost", ACTOR, None, ARTICLE, C)]


def test_marked_reply_wins_over_root():
    tags = [["e", A, "", "root"], ["e", B, "", "reply", C]]
    assert extract(event(1, tags)) == [Interaction("reply", ACTOR, B, target_author=C)]


def test_reply_to_root_only():
    assert extract(event(1, [["e", A, "", "root"]])) == [Interaction("reply", ACTOR, A)]


def test_positional_reply_uses_last_e():
    assert extract(event(1, [["e", A], ["e", B]])) == [Interaction("reply", ACTOR, B)]


def test_mention_is_not_a_reply():
    assert extract(event(1, [["e", A, "", "mention"]])) == []


def test_top_level_note_is_not_an_interaction():
    assert extract(event(1, [["t", "nostr"]])) == []


def test_quote():
    assert extract(event(1, [["q", A, "", C]])) == [Interaction("quote", ACTOR, A, None, C)]


def test_zap_sender_comes_from_the_zap_request():
    request = {"pubkey": SENDER, "tags": [["amount", "21000"]]}
    tags = [["p", C], ["e", A], ["description", json.dumps(request)]]
    assert extract(event(9735, tags)) == [Interaction("zap", SENDER, A, None, C, 21000)]


def test_zap_prefers_the_P_tag():
    tags = [["p", C], ["P", SENDER], ["description", json.dumps({"pubkey": B})]]
    assert extract(event(9735, tags)) == [Interaction("zap", SENDER, None, None, C)]


def test_zap_without_a_known_sender_is_ignored():
    assert extract(event(9735, [["p", C], ["description", "{broken"]])) == []


def test_zap_amount_out_of_range_is_dropped():
    request = {"pubkey": SENDER, "tags": [["amount", str(2**70)]]}
    assert extract(event(9735, [["p", C], ["description", json.dumps(request)]]))[0].amount_msat is None


def test_comment_targets_the_parent_not_the_root():
    tags = [["E", A], ["P", C], ["e", B], ["p", C]]
    assert extract(event(1111, tags)) == [Interaction("comment", ACTOR, B, None, C)]


def test_highlight_prefers_the_author_role():
    tags = [["a", ARTICLE], ["p", A, "", "mention"], ["p", C, "", "author"]]
    assert extract(event(9802, tags)) == [Interaction("highlight", ACTOR, None, ARTICLE, C)]


def test_report_of_a_profile():
    assert extract(event(1984, [["p", C, "spam"]])) == [Interaction("report", ACTOR, None, None, C)]


def test_article_is_not_an_interaction():
    assert extract(event(30023, [["d", "slug"]])) == []
