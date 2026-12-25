## ADDED Requirements

### Requirement: Simulator checks
CI SHALL compile the shared feverless scheme without signing on pull requests and pushes to main.

#### Scenario: Pull request
- **WHEN** a pull request targets main
- **THEN** the simulator build includes the embedded Widget and needs no release credentials

### Requirement: TestFlight delivery
A manual release from main SHALL use the release environment and upload a signed build to App Store Connect.

#### Scenario: Release with credentials
- **WHEN** a maintainer dispatches an upload with valid credentials
- **THEN** the app and Widget use the same incremented build number and their respective App Store profiles
- **AND** submission for App Review remains manual

#### Scenario: Missing credentials
- **WHEN** any required credential is absent
- **THEN** the release fails before signing and lists the missing configuration names
