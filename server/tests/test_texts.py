from lode.texts import (
    UNDETERMINED,
    detect,
    has_lookalikes,
    has_media,
    is_payload,
    is_sensitive,
    language_text,
    link_domain,
)


def test_links_references_and_custom_emoji_carry_no_language():
    text = language_text(":blobcat: Bonjour https://example.com/x nostr:npub1qqqqqqqqqqqqqq à tous", [["title", "Salut"]])
    assert text == "Salut Bonjour à tous"


def test_common_languages_are_recognized():
    assert detect("Die Innenminister von Bund und Ländern beraten heute über ein Böllerverbot") == "de"
    assert detect("Bonjour à tous, quelqu'un a testé ce nouveau client ?") == "fr"


def test_kana_and_hangul_decide_mixed_texts():
    assert detect("準備できた！ duration: 1sec.") == "ja"
    assert detect("오늘 release notes 읽었어") == "ko"


def test_chinese_characters_are_never_a_european_language():
    assert detect("就祝老中圣诞大吉吧😇") == "zh"
    assert detect("东京都涩谷区今天下雨了") == "zh"


def test_japanese_without_kana_stays_japanese():
    assert detect("東京都渋谷区神宮前") == "ja"


def test_a_few_chinese_characters_leave_the_language_alone():
    assert detect("Bonjour à tous, quelqu'un sait ce que veut dire 圣诞 ?") == "fr"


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


def test_machine_payloads_are_told_from_notes():
    assert is_payload('{"iv":"WlFctXPTn/maXoNZ","ct":"lnkSm1NEmnkPIJT548PeBHrVN5aGHefGXNtu"}')
    assert is_payload(' [{"type":"presence","payload":"online"}]\n')
    assert is_payload("Bk4yNXI0Y2xnTnJmSkRRbE9hQ2xhcVZ1d3pCZz09?iv=MTIzNDU2Nzg5MDEyMzQ1Ng==")
    assert is_payload("VCW1:2a5a3d784972771ced9470d5:f71ff5ec1b47754dccaa70a1c73b23")
    assert not is_payload("[Caishen Oracle: whale alert] 500 BTC moved")
    assert not is_payload("{not json, just braces}")
    assert not is_payload("[" * 100_000)
    assert not is_payload("https://example.com/a/very/long/path/to/an/image0123456789.jpg")
    assert not is_payload("nostr:nevent1qqsqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq0")
    assert not is_payload("夕方くらいから身体が痒いと思ったらなんか全身に蕁麻疹出てるんだが")
    assert not is_payload("AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAH")
    assert not is_payload("gm")


def test_pictures_and_videos_are_told_from_text_and_links():
    assert has_media(20, "", [])
    assert has_media(1, "https://blossom.example/abc", [["imeta", "url https://blossom.example/abc", "m image/png"]])
    assert has_media(1, "Sunrise https://cdn.example/a.JPG?w=1, again", [])
    assert has_media(1, '<p><img src="https://i.example/v.mp4"></p>', [])
    assert not has_media(1, "<strong>Testing</strong>\n\n<blockquote>Lorem ipsum</blockquote>", [])
    assert not has_media(1, "Free SOL https://ai.solhub.cc/?ref=7fgoi4", [])
    assert not has_media(1, "https://example.png.com/page https://x.example/a.jpg.html https://x.example/a.jpg/b", [])
