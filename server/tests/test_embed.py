from lode.embed import embedding_text


def test_links_shrink_to_their_domain():
    assert embedding_text("look https://image.nostr.build/abc.jpg now", []) == "look image.nostr.build now"


def test_nostr_references_are_dropped():
    text = "hi nostr:npub1qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq and note1zzzzzzzzzz!"
    assert embedding_text(text, []) == "hi and !"


def test_title_summary_and_comment_come_first():
    tags = [["title", "Gold"], ["d", "slug"], ["summary", "On sifting"], ["comment", "so true"]]
    assert embedding_text("body", tags) == "Gold On sifting so true body"


def test_whitespace_collapses_and_text_is_bounded():
    assert embedding_text("a\n\n  b", []) == "a b"
    assert len(embedding_text("x" * 5000, [])) == 1000
