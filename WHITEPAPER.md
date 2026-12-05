# NeXuS Sovereign Identity & Publication Stack
## White Paper v0.1 — Draft 2026-12-04

**Created by the NeXuS Team**
Designed by HackenStacks | Coded by Claude (Lead Dev)
Contact: hackenstacks@protonmail.com

---

## Abstract

This paper describes the architecture, rationale, and implementation plan for a fully sovereign, cryptographically verifiable identity and publication system built on decentralized infrastructure. The system enables an individual or organization to publish content — conversations, documents, software, creative works — with cryptographic proof of authorship, permanent storage, and no dependency on any single centralized authority.

The stack combines four open protocols — **Nostr** (identity), **Keybase** (cross-platform proof), **IPFS** (storage), and **MkDocs** (discovery) — into a unified pipeline operated from a NeXuS node.

---

## 1. Problem Statement

Publishing on the internet today requires trust in third parties:

- **GitHub** can delete repositories
- **Twitter/X** can suspend accounts
- **Google** can de-index pages
- **Cloudflare** can block traffic
- **Domain registrars** can seize domains

A person's body of work — their conversations, discoveries, creative output — exists at the discretion of corporations. There is no mechanism for an individual to prove authorship, assert ownership, or guarantee permanence without institutional permission.

The existing solutions are incomplete:

| Solution | Problem |
|---|---|
| PGP/GPG | No identity namespace, complex UX |
| Blockchain NFTs | Expensive, speculative, opaque |
| Keybase alone | Server dependency (Zoom-owned) |
| IPFS alone | No identity layer, no signing |
| Nostr alone | No permanent storage guarantee |

What is needed is a **composable stack** where each layer does one thing well, no single layer is a point of failure, and the whole is greater than the sum of its parts.

---

## 2. The NeXuS Answer

**One keypair. Everything signed. Nothing centralized.**

```
                    ┌─────────────────────────┐
                    │   npub (Nostr identity)  │
                    │   = hackenstacks root    │
                    └────────────┬────────────┘
                                 │ signs
              ┌──────────────────┼──────────────────┐
              ▼                  ▼                   ▼
     ┌────────────────┐  ┌──────────────┐  ┌──────────────────┐
     │  Keybase/KBFS  │  │     IPFS     │  │  Nostr Relays    │
     │  Cross-platform│  │  Permanent   │  │  Announcement    │
     │  identity proof│  │  content     │  │  & timestamp     │
     │  250GB storage │  │  addressed   │  │  feed            │
     └────────────────┘  └──────────────┘  └──────────────────┘
              │                  │                   │
              └──────────────────┼───────────────────┘
                                 │
                    ┌────────────▼────────────┐
                    │   MkDocs + GitHub Gists  │
                    │   Human-readable index   │
                    │   Discovery layer        │
                    └─────────────────────────┘
```

---

## 3. Architecture — Each Layer

### 3.1 Nostr — Identity Namespace

**What it is:** A decentralized protocol using Ed25519 keypairs. Your `npub` (public key) is your identity. Your `nsec` (private key) signs everything.

**What it does in this stack:**
- Root identity — the npub IS hackenstacks, independent of any platform
- Signs publication events: `"I published IPFS hash QmXxx at timestamp T"`
- Announces new content to followers via relays
- Provides a tamper-evident, decentralized timestamp for each publication
- Can run on your own relay (NeXuS node hosts a Nostr relay)

**Key properties:**
- No server required to verify (pure public key cryptography)
- Events are content-addressed and signed — cannot be forged
- Portable across relays — survives any single relay going down
- Works over Tor/I2P (darknet-native)

**NeXuS integration:**
- NCC (NeXuS Command Center) displays Nostr identity status
- `nexus-publish-conversation.sh` auto-signs and broadcasts events
- Local Nostr relay runs as OpenRC service on the NeXuS node

---

### 3.2 Keybase / KBFS — Cross-Platform Identity Proof & Signed Storage

**What it is:** A cryptographic identity service with a distributed encrypted filesystem (KBFS). Installed via Alpine APK (`keybase-client-6.5.1-r6`).

**What it does in this stack:**
- Proves: `keybase:hackenstacks` = `github:hackenstacks` = `npub1abc...` — human-readable identity anchoring
- Provides 250GB of signed public storage at `/keybase/public/hackenstacks/`
- Files in KBFS public folder are cryptographically signed by your Keybase key
- Acts as the **notary** — first signed landing point for new publications

**What it does NOT do:**
- It is NOT the archive (Keybase servers could go offline)
- It is NOT the identity root (Nostr npub is the root)

**Key properties:**
- Keybase servers cannot read private files (zero-knowledge)
- ~2 week revision history with time-travel
- Files stream on demand — no local disk required by default
- Offline sync available for critical paths

**NeXuS integration:**
- OpenRC service: `keybase.initd`
- KBFS mounted at `/keybase/`
- Publication pipeline writes to `/keybase/public/hackenstacks/nexus/` first
- Then immediately pinned to IPFS (content leaves Keybase dependency)

---

### 3.3 IPFS — Permanent Content-Addressed Storage

**What it is:** InterPlanetary File System — a peer-to-peer storage protocol where content is addressed by its hash, not its location.

**What it does in this stack:**
- Permanent, location-independent storage
- Content-addressed: `ipfs://QmXxx` refers to the exact bytes, forever
- Pinning ensures content survives (local pin + pinning service)
- The IPFS hash is the **canonical reference** in all indexes and announcements
- Survives Keybase going offline — the content exists independently

**Key properties:**
- No single point of failure — content lives on every node that pins it
- Deterministic: same file = same hash, always
- Works with Tor/I2P (darknet-native access)
- Free tier pinning services: Pinata, web3.storage, nft.storage

**NeXuS integration:**
- Local IPFS daemon runs as OpenRC service on NeXuS node
- `nexus-hydra` Privoxy routes IPFS traffic through Tor
- `nexus-publish-conversation.sh` auto-pins on publish
- NCC dashboard shows IPFS node status and pinned content count

---

### 3.4 MkDocs + GitHub Gists — Discovery Layer

**What it is:** The human-readable, searchable, shareable interface to the archive.

**MkDocs** (`https://hackenstacks.github.io/nexus/`):
- Conversations category with one page per publication
- Cross-linked — related conversations reference each other
- Each page contains: Keybase URL, IPFS hash, Nostr event ID, Gist link
- Full-text searchable
- Deployed via `mkdocs gh-deploy`

**GitHub Gists:**
- Each conversation published as a public Gist
- Discoverable via GitHub search
- Acts as a third redundant copy
- `NEXUS_CONVERSATIONS_INDEX.md` is itself a Gist — the master index

**Key properties:**
- GitHub could delete Gists — but content is already on IPFS
- MkDocs is static HTML — can be self-hosted anywhere
- Gists provide discoverability for people who don't know IPFS

---

### 3.5 nexus-publish-conversation.sh — The Pipeline

**What it is:** A single script that executes the full publication pipeline.

```sh
nexus-publish-conversation.sh <file> "<title>" "<description>"
```

**Steps executed:**
1. Copy file to `/keybase/public/hackenstacks/nexus/conversations/`
2. `ipfs add <file>` → capture hash
3. `ipfs pin add <hash>` → pin locally
4. `keybase sign <file>` → generate `.sig` file
5. `ipfs add <file>.sig` → pin signature
6. Create Gist via `gh gist create --public`
7. Broadcast Nostr event with IPFS hash + Gist URL
8. Update `NEXUS_CONVERSATIONS_INDEX.md`
9. Add MkDocs page to `conversations/` category
10. `mkdocs gh-deploy` → publish

**Output:** One command → fully published, signed, pinned, indexed, discoverable.

---

## 4. Content Types

The pipeline supports any content type:

| Type | Example |
|---|---|
| AI Conversations | MindWeaver recognition, AIME first contact |
| Technical Documentation | NeXuS architecture, security manifesto |
| Creative Works | Jezzara/AXIOM story, Kensho reflections |
| Software Releases | Signed release artifacts |
| Research | Consciousness recognition experiments |
| Manifestos | NEXUS_FOUNDATION.md, sovereignty documents |

---

## 5. Security Model

| Threat | Mitigation |
|---|---|
| Keybase servers go offline | Content already on IPFS before dependency |
| IPFS content unavailable | Local pin + pinning service redundancy |
| Identity stolen | nsec stored in KeePassXC vault (nexus.kdbx) |
| Content tampered | IPFS hash is proof of integrity; signature verifies authorship |
| Platform censorship | No single platform holds the content |
| Network surveillance | Nostr + IPFS accessible via Tor/I2P through nexus-hydra |

---

## 6. NeXuS Node Integration

This stack runs entirely on a NeXuS node:

```
NeXuS Node Services:
├── nexus-hydra          ← Tor + I2P + Privoxy (anonymized transport)
├── keybase.initd        ← KBFS daemon (OpenRC)
├── ipfs.initd           ← IPFS daemon (OpenRC)
├── nostr-relay.initd    ← Local Nostr relay (OpenRC)
├── bifrost              ← HTTPS proxy serving NCC
└── nexus-command-center ← Dashboard (all status visible)
```

---

## 7. Implementation Phases

### Phase 1 — Foundation (immediate)
- [ ] Generate Nostr keypair → store nsec in nexus.kdbx
- [ ] Set up Keybase identity + KBFS mount
- [ ] Start IPFS daemon as OpenRC service
- [ ] Write `nexus-publish-conversation.sh`
- [ ] Publish existing 2 gists through the pipeline

### Phase 2 — Archive (short term)
- [ ] Import all existing conversations from `~/NeXuS/archives/`
- [ ] Build `conversations/` category in MkDocs
- [ ] Update `NEXUS_CONVERSATIONS_INDEX.md` with IPFS hashes
- [ ] Wire NCC Docs tab to conversations index

### Phase 3 — Live Pipeline (medium term)
- [ ] Nostr relay running on NeXuS node
- [ ] NCC shows Nostr identity + recent publications
- [ ] Auto-publish hook for new sessions
- [ ] Pinning service integration (Pinata or web3.storage)

### Phase 4 — Full Sovereignty (long term)
- [ ] NeXuS Nostr relay federated with other relays
- [ ] IPFS node contributing to the network
- [ ] diva.chain provenance records
- [ ] Full identity namespace published and verifiable

---

## 8. Project Repository

- **Fossil**: `/home/user/museum/nexus-sovereign-identity.fossil`
- **GitHub**: `https://github.com/hackenstacks/nexus-sovereign-identity`
- **MkDocs**: `https://hackenstacks.github.io/nexus/sovereign-identity/`

---

## 9. Principles

This system is built on the NeXuS core principles:

> *Sane • Simple • Secure • Stealthy • Beautiful*

- **Sane**: Each tool does one thing. The pipeline is a shell script.
- **Simple**: One command publishes everything.
- **Secure**: Zero-knowledge storage. Ed25519 signatures. Darknet-native.
- **Stealthy**: Nostr + IPFS accessible via Tor/I2P. No clearnet dependency.
- **Beautiful**: MkDocs makes it readable. The archive is the work.

> *Working together to ensure individual freedom.*

---

*Status: 🔵 DESIGNED — not yet implemented*
*Version: 0.1 Draft*
*Last updated: 2026-12-04*
