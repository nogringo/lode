from coincurve import PrivateKey

from lode.nostr import compute_id, is_valid, mentioned_pubkeys, replace_key

# A real note: emoji, full-width spaces and line breaks exercise NIP-01 serialization.
REAL_NOTE = {
    "content": "🎵サンサンサンサン アサヒサ～ン🌞\n　みんなよろこぶ チカラコブ\n　おひさまよろこぶ チカラコブ\n　ｿｰﾗｰ ｿｰﾗｰ ソーラーパワーだ。\n　ア・サ・ヒ・サ・ン！🌞　ﾊｯ!\n　おひさままぶしい あったか～い\n　こんないいもの あったか～い!?\n　やねもよろこぶ チカラコブ\n　みんなよろこぶ チカラコブ\n　ｿｰﾗｰ ｿｰﾗｰ ソーラーパワーだ。\n　チ・カ・ラ・コ・ブ！💪",
    "created_at": 1796236414,
    "id": "002bfec22727134531d853ca818c6e0ad6a26946e50c90efb854f1e9cb9275a4",
    "kind": 1,
    "pubkey": "8c631ec0c4d2b616d118d9bb048ce9a9450c05f19d9b63b65acd94168fae6826",
    "sig": "18c83523c5b52b3c3bffb29f2fa77f5f9ec5011a2461f81e0b6e111b89b4d307c48f859b831650311e540d38827ff61b9cfa47c701204ad65150fe95c391ca18",
    "tags": [
        [
            "client",
            "algia",
            "31990:2c7cc62a697ea3a7826521f3fd34f0cb273693cbe5e9310f35449f43622a5cdc:algia",
            "wss://nostr.compile-error.net",
        ]
    ],
}

NOW = 1_800_000_000


def signed(**fields):
    key = PrivateKey()
    event = {"pubkey": key.public_key_xonly.format().hex(), "created_at": NOW, "kind": 1, "tags": [], "content": "hi"}
    event.update(fields)
    event["id"] = compute_id(event["pubkey"], event["created_at"], event["kind"], event["tags"], event["content"])
    event["sig"] = key.sign_schnorr(bytes.fromhex(event["id"])).hex()
    return event


def test_real_note_is_valid():
    assert is_valid(REAL_NOTE, now=NOW)


def test_signed_event_is_valid():
    assert is_valid(signed(tags=[["t", "nostr"]], content='quote " backslash \\ tab \t'), now=NOW)


def test_tampered_content_is_rejected():
    event = signed()
    event["content"] = "changed"
    assert not is_valid(event, now=NOW)


def test_signature_from_another_key_is_rejected():
    event, other = signed(), signed()
    event["sig"] = other["sig"]
    assert not is_valid(event, now=NOW)


def test_event_from_the_future_is_rejected():
    assert not is_valid(signed(created_at=NOW + 3600), now=NOW)


def test_nul_character_is_rejected():
    assert not is_valid(signed(content="a\x00b"), now=NOW)
    assert not is_valid(signed(tags=[["t", "a\x00b"]]), now=NOW)


def test_uppercase_id_is_rejected():
    event = signed()
    event["id"] = event["id"].upper()
    assert not is_valid(event, now=NOW)


def test_non_string_tag_value_is_rejected():
    assert not is_valid(signed(tags=[["t", 1]]), now=NOW)


def test_lone_surrogate_is_rejected():
    event = signed()
    event["content"] = "\ud800"
    assert not is_valid(event, now=NOW)


def test_replace_key():
    pk = "a" * 64
    assert replace_key(1, pk, []) is None
    assert replace_key(7, pk, []) is None
    assert replace_key(0, pk, []) == f"0:{pk}"
    assert replace_key(3, pk, []) == f"3:{pk}"
    assert replace_key(10003, pk, []) == f"10003:{pk}"
    assert replace_key(30023, pk, [["d", "slug"]]) == f"30023:{pk}:slug"
    assert replace_key(30023, pk, []) == f"30023:{pk}:"


# NIP-19's own examples.
NPUB = "npub10elfcs4fr0l0r8af98jlmgdh9c8tcxjvz9qkw038js35mp4dma8qzvjptg"
NPUB_HEX = "7e7e9c42a91bfef19fa929e5fda1b72e0ebc1a4c1141673e2794234d86addf4e"
NPROFILE = "nprofile1qqsrhuxx8l9ex335q7he0f09aej04zpazpl0ne2cgukyawd24mayt8gpp4mhxue69uhhytnc9e3k7mgpz4mhxue69uhkg6nzv9ejuumpv34kytnrdaksjlyr9p"
NPROFILE_HEX = "3bf0c63fcb93463407af97a5e5ee64fa883d107ef9e558472c4eb9aaaefa459d"


def test_mentions_are_read_from_npubs_and_nprofiles():
    content = f"gm nostr:{NPUB} and nostr:{NPROFILE}, again nostr:{NPUB}"
    assert mentioned_pubkeys({"content": content, "tags": []}) == [NPUB_HEX, NPROFILE_HEX]


def test_only_well_formed_mentions_count():
    broken = NPUB[:-1] + ("q" if NPUB[-1] != "q" else "p")
    assert mentioned_pubkeys({"content": f"{NPUB} nostr:{broken} nostr:note1{NPUB[5:]}", "tags": []}) == []


def test_a_bridged_post_mentions_the_real_keys_its_tags_list():
    real = "ab" * 32
    tags = [["p", NPUB_HEX], ["p", real]]
    bridged = tags + [["proxy", "https://mastodon.example/users/a/statuses/1", "activitypub"]]
    assert mentioned_pubkeys({"content": f"nostr:{NPUB} hi", "tags": bridged}) == [real]
    assert mentioned_pubkeys({"content": f"nostr:{NPUB} hi", "tags": tags}) == [NPUB_HEX]
