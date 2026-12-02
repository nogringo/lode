from lode.texts import UNDETERMINED, detect, has_lookalikes, is_sensitive, language_text, link_domain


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


def test_words_mixing_latin_with_letters_that_look_latin_are_spotted():
    assert has_lookalikes("💎 ᎩΟur Ꮪolana wallet is eligiblΕ for free SOL!")
    assert not has_lookalikes("Your Solana wallet")
    assert not has_lookalikes("Привет всем, hello")


def test_the_first_link_names_the_domain():
    assert link_domain("free SOL! https://WWW.Solhub.cc/?ref=x and https://other.org") == "solhub.cc"
    assert link_domain("gm") is None


def test_content_marked_sensitive_is_recognized():
    assert is_sensitive("a cat", [["content-warning", "spoilers"]])
    assert is_sensitive("a cat", [["L", "content-warning"], ["l", "nudity", "content-warning"]])
    assert is_sensitive("a cat", [["t", "NSFW"]])
    assert is_sensitive(":nsfw: drawing https://media.example/a.webp", [])
    assert is_sensitive("drawing https://media.misskeyusercontent.com/io/a.webp?sensitive=true", [])
    assert not is_sensitive("#nsfwish is not a tag here, nor is sensitive=false", [["t", "art"]])
