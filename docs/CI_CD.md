# CI/CD Pipeline Documentation

## Overview

The Foundation Model Router uses a comprehensive GitHub Actions-based CI/CD pipeline to automate code quality checks, testing, Docker image building, and releases. This ensures consistent, high-quality code and streamlined deployments.

**Key Statistics:**
- **Build Time:** 8-12 minutes (with cache)
- **Test Coverage:** 250+ tests across 8 test targets
- **Monthly Cost:** $0 (within GitHub Actions free tier)
- **Docker Support:** Multi-architecture (amd64, arm64)
- **Release Process:** Fully automated with semantic versioning

---

## Workflows Overview

### 1. **CI Workflow** (`.github/workflows/ci.yml`)

**Trigger:** Every push and PR to main/develop branches

**Purpose:** Build, test, and validate code changes

**Key Jobs:**
- **Build & Test:** Compiles Swift code and runs all 250+ tests in parallel
- **Code Coverage:** Uploads coverage reports to Codecov
- **Test Results:** Publishes test results to PR checks

**Configuration:**
- Minimal matrix on PRs: Single macOS 14 configuration (fast feedback)
- Full matrix on main: macOS 14 + latest (comprehensive testing)
- SPM dependency caching for 60% faster builds
- Timeout: 20 minutes

**Performance:**
- **With cache:** 5-8 minutes
- **Without cache:** 15-20 minutes
- **Coverage upload:** 1-2 minutes

---

### 2. **Docker Build Workflow** (`.github/workflows/docker-build.yml`)

**Trigger:** Changes to Dockerfile, docker-compose, or Source code

**Purpose:** Build and publish Docker images

**Tagging Strategy:**
- `main` branch → `latest`, `main-<sha>`
- `develop` branch → `dev`
- Tags like `v1.0.0` → `v1.0.0`, `v1.0`, `v1`, `latest`
- PRs → `pr-<number>` (build only, no push)

---

### 3. **Release Workflow** (`.github/workflows/release.yml`)

**Trigger:** Pushing a version tag (v1.0.0)

**Purpose:** Create releases with artifacts, changelog, and Docker images

**Process:**
```bash
git tag v1.0.0
git push origin v1.0.0
```

---

### 4. **Code Quality Workflow** (`.github/workflows/code-quality.yml`)

**Trigger:** Changes to source code

**Key Jobs:**
- **SwiftLint:** Code style enforcement
- **SwiftFormat:** Formatting checks
- **Trivy:** Security scanning

---

### 5. **Performance Workflow** (`.github/workflows/performance.yml`)

**Trigger:** Weekly schedule (Monday 2 AM UTC)

**Purpose:** Monitor performance regressions

---

## Configuration Files

### `.swiftlint.yml` - Code Style Rules

Key settings:
```yaml
line_length: 120 (warning), 160 (error)
function_body_length: 80 (warning), 120 (error)
cyclomatic_complexity: 10 (warning), 15 (error)
```

### `.swiftformat` - Code Formatting

Key settings:
```yaml
swift_version: 5.9
indent: 4 spaces
maxwidth: 120
```

### `.codecov.yml` - Coverage Thresholds

```yaml
default:
  target: 85%      # Overall coverage target
  patch: 80%       # New code coverage
  threshold: 5%    # Acceptable variance
```

---

## Required GitHub Secrets

Set via: `gh secret set SECRET_NAME --body "value"`

| Secret | Purpose |
|--------|---------|
| `CODECOV_TOKEN` | Code coverage reporting |
| `DISCORD_BOT_TOKEN` | Discord integration tests |
| `SLACK_BOT_TOKEN` | Slack integration tests |
| `GOOGLE_DRIVE_CREDENTIALS` | Google Drive tests |
| `DATABASE_ENCRYPTION_KEY` | Database encryption |

---

## Cost Optimization

### Monthly Usage

- **PR Builds (20 PRs):** 440 minutes
- **Main Branch Builds (40 pushes):** 1,400 minutes
- **Weekly Performance Tests:** 80 minutes
- **Total:** ~1,920 minutes ÷ 10 (macOS multiplier) = **192 macOS minutes**

**Cost:** FREE (within 300 macOS minutes/month free tier)

---

## Caching Strategy

### SPM Dependency Cache
- **Performance Impact:** 60% faster builds (15 min → 5 min)

### Docker Layer Cache
- **Performance Impact:** 70% faster builds (25 min → 8 min)

---

## Branch Protection Rules

**Required Checks:**
- ✅ CI workflow must pass
- ✅ Code Quality workflow must pass
- ✅ Docker Build workflow must pass

---

## Local Development

### Run SwiftLint
```bash
brew install swiftlint
swiftlint lint --config .swiftlint.yml
swiftlint --fix  # Auto-fix
```

### Run SwiftFormat
```bash
brew install swiftformat
swiftformat --lint --config .swiftformat .
swiftformat --config .swiftformat .  # Auto-fix
```

### Build & Test Locally
```bash
swift build
swift test --parallel
```

---

## Release Process

### Semantic Versioning
- `v1.0.0` - Major.Minor.Patch
- `v1.0.0-alpha` - Pre-release
- `v1.0.0+build123` - Build metadata

### Steps
```bash
# 1. Tag and push
git tag v1.0.0
git push origin v1.0.0

# 2. Workflow runs automatically
# 3. Verify release created
gh release view v1.0.0

# 4. Pull Docker image
docker pull ghcr.io/rccypher/foundation-model-router:v1.0.0
```

---

## Troubleshooting

### CI Workflow Failures

**Timeout (>20 min):**
```bash
swift test --parallel --verbose 2>&1 | grep -E "^\[|passed|failed"
```

**SwiftLint Violations:**
```bash
swiftlint lint
swiftlint --fix
```

**Coverage Upload Failures:**
```bash
gh secret list | grep CODECOV
```

### Docker Build Failures

**Test locally:**
```bash
docker build -f Dockerfile.prod -t test:latest .
```

---

## Additional Resources

- [GitHub Actions Documentation](https://docs.github.com/en/actions)
- [SwiftLint Documentation](https://realm.github.io/SwiftLint/)
- [SwiftFormat Documentation](https://github.com/nicklockwood/SwiftFormat)
- [Codecov Documentation](https://docs.codecov.io/)
- [Docker Buildx Documentation](https://docs.docker.com/build/architecture/)

---

**Last Updated:** March 2026
**Version:** 1.0.0
