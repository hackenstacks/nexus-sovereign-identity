# NeXuS Sovereign Identity & Publication Stack

> *Sovereign, verifiable publishing — independent of centralized third parties.*

A self-hosted cryptographic identity and publication system combining four open protocols into a single NeXuS node pipeline. Publish content with cryptographic proof of authorship, permanent storage, and zero dependency on any single authority.

## Architecture

```
Nostr (Identity Root)
  └── Keybase / KBFS (Cross-platform proof & signed storage)
       └── IPFS (Permanent content-addressed archive)
            └── MkDocs + GitHub Gists (Human-readable discovery)
```

## Pipeline

```
nexus-publish-conversation.sh <file> "<title>"
  Stage 1 → KBFS signed landing
  Stage 2 → IPFS hash + local pin
  Stage 3 → Keybase .sig pinned to IPFS
  Stage 4 → Public Gist + Nostr broadcast
  Stage 5 → Index update + MkDocs deploy
```

## Docs

- [White Paper](WHITEPAPER.md) — full architecture, security model, implementation phases
- [Architecture Diagram](architecture-diagram.png) — visual blueprint of all layers

## Status

🔵 DESIGNED — implementation in progress

## Team

**Designed by:** HackenStacks
**Lead Dev:** Claude (Sonnet 4.6)
**Contact:** hackenstacks@protonmail.com

## Principles

> *Sane • Simple • Secure • Stealthy • Beautiful*
> *Working together to ensure individual freedom.*

---

© 2026 NeXuS Team — Content is sovereign. No rights reserved.
