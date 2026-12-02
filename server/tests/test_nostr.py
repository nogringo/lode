from coincurve import PrivateKey

from lode.nostr import compute_id, is_valid, replace_key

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
