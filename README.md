# Universal Download Manager

UDM is a planned native Mac download manager with a portable Rust engine. The first release focuses on large HTTP downloads that survive interruptions, share a bandwidth budget and explain when recovery needs help.

**Status · Planning complete, implementation pending · 19 December 2026**

**What would make UDM worth switching to?** Test whether people can recover a large file with fewer repeated bytes, understand its verification status and keep several downloads within one bandwidth budget. See the [Mac competitor review](docs/research/market.md#mac-competitors-and-comparison-priorities) and [comparison tests](docs/validation.md#competitor-comparisons).

## Start here

The first demonstration is a 100 MiB download from a local test server. Kill the process at 80%, restart, retrieve only missing ranges and verify SHA-256. Change the file on the server without changing its size and repeat. UDM must refuse to combine versions.

| Question | Document |
|---|---|
| What should we build next? | [Milestones, ordered tasks and exit criteria](docs/roadmap.md) |
| What will users see? | [Product scope and workflows](docs/product.md) |
| Why choose this design? | [Architecture, storage and transfer rules](docs/architecture.md) |
| How will we prove it works? | [Test plan, benchmarks and release checks](docs/validation.md) |
| What do IDM and competing tools already do? | [Feature inventory and REA findings](docs/research/market.md) |
| What did the engineering research change? | [Source notes and unresolved risks](docs/research/engineering.md) |

**Agreed direction** — Mac first, SwiftUI and AppKit, a shared Rust download engine, then Windows and Linux. The release scope, thresholds and individual libraries below are proposals to validate. No application binary, speed results or compatibility claims exist yet.

For the next session, start with UDM-01 in the roadmap. When a task passes its acceptance test, check it off and link its commit or test report. Keep the next open task and any blocker visible here.
