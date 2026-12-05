# NeXuS Sovereign Identity & Publication Stack

> *Sovereign, verifiable publishing — independent of centralized third parties.*

A self-hosted cryptographic identity and publication system combining four open protocols into a single NeXuS node pipeline. Publish content with cryptographic proof of authorship, permanent storage, and zero dependency on any single authority.

---

## Architecture

```
Nostr (Identity Root — Ed25519 keypair)
  └── Keybase / KBFS (Cross-platform proof & signed storage — 250GB)
       └── IPFS (Permanent content-addressed archive)
            └── MkDocs + GitHub Gists (Human-readable discovery)
                 └── nexus-hydra (Tor + I2P transport — anonymous)
```

See [architecture-diagram.png](architecture-diagram.png) for the full visual blueprint.

---

## Publication Pipeline

```
nexus-publish-conversation.sh <file> "<title>"   [PLANNED]

  Stage 1 → KBFS signed landing (/keybase/public/hackenstacks/)
  Stage 2 → IPFS hash + local pin
  Stage 3 → Keybase .sig pinned to IPFS
  Stage 4 → Public Gist + Nostr broadcast event
  Stage 5 → Index update + MkDocs deploy
```

---

## What Exists Now

| Component | Status | Location |
|---|---|---|
| White Paper | ✅ Written | `WHITEPAPER.md` |
| Architecture Diagram | ✅ Done | `architecture-diagram.png` |
| IPFS node setup | ✅ Scripts exist | `scripts/ipfs/` |
| Darknet publish | ✅ Working | `scripts/nexus-darknet-publish.sh` |
| Keybase client | ✅ Installed | `apk add keybase-client` |
| nexus-publish-conversation.sh | 🔵 Planned | Phase 1 |
| Nostr keypair + relay | 🔵 Planned | Phase 1 |
| KeePassXC nsec vault | 🔵 Planned | Phase 1 |
| MkDocs conversations/ | 🔵 Planned | Phase 2 |

---

## Docs

- [White Paper](WHITEPAPER.md) — full architecture, security model, implementation phases
- [Architecture Diagram](architecture-diagram.png) — visual blueprint of all layers

---

## Status

🔵 DESIGNED — foundation scripts exist, full pipeline in development

---

## Team

**Designed by:** HackenStacks
**Lead Dev:** Claude (Sonnet 4.6)
**Contact:** hackenstacks@protonmail.com

---

## Principles

> *Sane • Simple • Secure • Stealthy • Beautiful*
> *Working together to ensure individual freedom.*

---

© 2026 NeXuS Team — Content is sovereign. No rights reserved.
