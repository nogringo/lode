from lode.languages import UNDETERMINED, detect, language_text


def test_links_references_and_custom_emoji_carry_no_language():
    text = language_text(":blobcat: Bonjour https://example.com/x nostr:npub1qqqqqqqqqqqqqq à tous", [["title", "Salut"]])
    assert text == "Salut Bonjour à tous"


def test_common_languages_are_recognized():
    assert detect("Die Innenminister von Bund und Ländern beraten heute über ein Böllerverbot") == "de"
    assert detect("Bonjour à tous, quelqu'un a testé ce nouveau client ?") == "fr"


def test_kana_and_hangul_decide_mixed_texts():
    assert detect("準備できた！ duration: 1sec.") == "ja"
    assert detect("오늘 release notes 읽었어") == "ko"


def test_too_little_text_is_undetermined():
    assert detect("") == UNDETERMINED
    assert detect("gm") == UNDETERMINED
