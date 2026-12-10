<!--
Sync Impact Report
- Version change: 1.0.0 → 1.1.0
- Modified principles: I. Layered MVVM Architecture → I. Package-Bounded MVVM Architecture;
  IV. Domain-Centered Data Boundaries → IV. JLPTCore Domain and Data Boundaries
- Added sections: explicit JLPTCore package and target rules; publisher-based repository contracts
- Removed sections: Core/Data and Core/Domain project layout
- Follow-up TODOs: confirm the project's original ratification date
-->

# JlptFlashCards Constitution

## Core Principles

### I. Package-Bounded MVVM Architecture

The project MUST contain exactly one iPhone app target and one local Swift package named
`JLPTCore`. `JLPTCore` MUST expose exactly two library products and targets: `JLPTDomain` and
`JLPTData`. `JLPTData` MUST depend on `JLPTDomain`; `JLPTDomain` MUST NOT depend on `JLPTData`
or on presentation or persistence frameworks.

The app MUST use SwiftUI, Combine, and MVVM. Dependencies MUST be assembled and injected from
the app's composition root. Repository contracts MUST live in `JLPTDomain`, and concrete
implementations MUST live in `JLPTData`. Domain code MUST remain independent of SwiftUI,
SwiftData, network DTOs, and concrete repository implementations. Abstractions MUST be
introduced when they serve a concrete requirement such as substitution, isolation, or test
control.

This package boundary keeps vocabulary practice rules portable and testable while allowing the
app and data infrastructure to change independently.

### II. Explicit Navigation Ownership

Navigation MUST be coordinated by a Coordinator implemented with Combine. The Coordinator and
its routes MUST live under `UI/Navigation/`. The Coordinator MUST own navigation state, make
route decisions, and handle navigation requests published by screen ViewModels. Views MUST
forward user interactions to their ViewModels and MUST NOT decide routes. Every navigation
subscription MUST have explicit ownership and a defined lifetime.

Centralized route decisions prevent screens from accumulating flow logic and make navigation
behavior observable in tests.

### III. State-Driven Presentation

The app MUST define one shared generic enum named `ViewState<Value>` under `UI/Extensions/`
with exactly four cases: `idle`, `loading`, `loaded(Value)`, and `failed(String)`. Each screen
ViewModel MUST own its presentation state and expose it through `@Published private(set)`.
State updates MUST occur on the main actor. Each screen View MUST render its ViewModel's state,
and the message in `failed(String)` MUST be safe and understandable for the user.

User-facing error mappings MUST live under `UI/Extensions/`. ViewModels MUST consume use-case
outputs and user-facing mappings without importing `JLPTData` or SwiftData.

Each screen View and ViewModel MUST remain together in a feature folder using this convention:
`UI/Views/<ScreenName>View/<ScreenName>View.swift` and
`UI/Views/<ScreenName>View/<ScreenName>ViewModel.swift`.

State-driven presentation gives every screen a consistent lifecycle and keeps user-facing
failure handling at the presentation boundary.

### IV. JLPTCore Domain and Data Boundaries

`JLPTDomain` MUST be organized as:

```text
JLPTDomain/
  Models/
  Protocols/
  UseCases/
```

Domain Models MUST contain domain entities. Protocols MUST contain narrow repository contracts,
`RepositoryError`, and only the capabilities required by their callers. UseCases MUST
coordinate local repositories, remote repositories, or both according to the operation. Every
use-case entry point MUST be named `execute`.

`JLPTData` MUST be organized as:

```text
JLPTData/
  Networking/
  DTOs/
  Mappers/
  LocalStore/
  Repositories/
    Local/
    Remote/
```

Networking MUST own the injectable API client, endpoint definitions, and typed networking
errors. DTOs MUST hold network transfer objects, and Mappers MUST convert DTOs into domain
entities. LocalStore MUST hold SwiftData persistence models separate from domain entities.
Local repository implementations MUST live under `Repositories/Local`; network-backed
implementations MUST live under `Repositories/Remote`.

Repository and use-case operations that are asynchronous MUST expose
`AnyPublisher<Output, RepositoryError>`. The local cache MUST have a distinct write capability
from its read capability so callers that only read cannot write accidentally. Each repository
implementation MUST map lower-level failures, including networking and persistence failures,
to the appropriate `RepositoryError` case while preserving the underlying cause for diagnostics.

Concrete data dependencies MUST be constructed in `App/`, which contains the app entry point and
composition root. The composition root MUST inject use cases into ViewModels. ViewModels MUST
remain independent of `JLPTData` and SwiftData.

Explicit boundaries prevent infrastructure representations from leaking into learning rules or
screen code and keep each capability substitutable in tests.

### V. Deterministic, Private, Resource-Safe Practice

Round logic MUST be testable with a controllable clock and simulated speech events. Dependencies
MUST be injectable so tests can use deterministic clocks, mock transports, mock repositories,
and other controlled collaborators as appropriate. Timers, Combine subscriptions, microphone
capture, and speech playback MUST have explicit owners. Each resource MUST stop or cancel when
its owning feature ends. Microphone audio and speech transcripts MUST NOT be written to logs.

Cancellation MUST be handled separately from failure. Repository failures MUST preserve their
causes for diagnostics, while domain failures MUST be converted into user-safe messages only at
the presentation boundary.

Deterministic lifecycle control makes practice rounds reliable under test and prevents leaked
subscriptions, active capture, playback, or sensitive data.

## Platform and Structure

The product is an iPhone-only app with exactly one iPhone app target and MUST target iOS 27.0,
matching the deployment target configured for the existing `JlptFlashCards` application target.
The app target MUST use this structure:

```text
App/
  <entry point and composition root>
UI/
  Navigation/
  Extensions/
  Views/
    <ScreenName>View/
      <ScreenName>View.swift
      <ScreenName>ViewModel.swift
```

Features MUST remain within the confirmed vocabulary-practice scope. Gameplay rules, screen
behavior, and API details MUST be defined in feature specifications rather than inferred from
this constitution.

## Verification and Delivery

Changes MUST build the affected Xcode targets, test the affected targets, and run the project's
configured lint checks before delivery. Verification MUST cover repository contracts and use
case behavior with deterministic collaborators when those areas change, and MUST cover screen
flows with UI tests when presentation or navigation changes. Material assumptions and any
unverified checks MUST be identified in the handoff.

## Governance

This constitution governs architecture, boundaries, lifecycle ownership, privacy, and quality
gates for the project. Feature specifications and implementation plans MUST comply with it;
when a conflict exists, this document takes precedence unless it is amended first.

Amendments MUST describe the affected principles, rationale, compatibility impact, and required
migration or follow-up work. An amendment MUST update the Sync Impact Report, version, and last
amended date, and MUST be reviewed for compliance with every principle before it is accepted.
The project MUST retain the constitution's heading structure and MUST NOT leave unexplained
placeholder tokens.

Versioning follows semantic versioning for governance: MAJOR increments for incompatible
principle removals or redefinitions; MINOR increments for new principles or materially expanded
requirements; PATCH increments for clarifications and non-semantic corrections. Every change
review MUST check the affected plans, tasks, implementation, and tests for compliance.

**Version**: 1.1.0 | **Ratified**: TODO(RATIFICATION_DATE): confirm original adoption date | **Last Amended**: 2026-12-09
