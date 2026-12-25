import os

DATABASE_URL = os.environ.get("DATABASE_URL", "postgresql://lode:lode@localhost:5432/lode")
# The address clients sign in NIP-98 `u` tags, when the server runs behind a proxy.
PUBLIC_URL = os.environ.get("LODE_PUBLIC_URL")

# The people Lode reads: a list reviewed key by key, and its halo, those that at least two people on it follow.
ALLOWLIST_URL = os.environ.get(
    "LODE_ALLOWLIST_URL", "https://raw.githubusercontent.com/nogringo/nostr-allowlist/main/pubkeys.txt"
)
HALO_URL = os.environ.get("LODE_HALO_URL", "https://agate.uid.ovh/data/halo.json")

RELAYS = [
    "wss://relay.primal.net",
    "wss://relay.ditto.pub",
    "wss://relay.nos.social",
    "wss://relay.snort.social",
    "wss://relay.nostr.net",
    "wss://offchain.pub",
    "wss://nostr.oxtr.dev",
    "wss://relay.coinos.io",
    "wss://relay.divine.video",
    "wss://yabu.me",
    "wss://nostr.einundzwanzig.space",
]

# Relays that keep everyone's latest profile and lists, however old.
LIST_RELAYS = ["wss://purplepag.es", "wss://relay.primal.net"]

EMBEDDING_DIMENSIONS = 384

CONTENT_KINDS = [1, 20, 21, 22, 9802, 30023, 34235, 34236]
INTERACTION_KINDS = [6, 7, 16, 1111, 1984]
LIST_KINDS = [0, 3, 10000, 10003, 10015]
KINDS = CONTENT_KINDS + INTERACTION_KINDS + LIST_KINDS

# On 2026-12-02 the most active humans posted up to ~230 a day; machines posted thousands.
CONTENT_PER_AUTHOR_PER_DAY = 300
