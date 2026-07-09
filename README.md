# Office Sense

Phoenix LiveView prototype for the Jiran Hackathon Office Sense dashboard.

## Requirements

```bash
elixir --version
mix --version
```

Recommended local versions:

```text
Elixir 1.20.2
Erlang/OTP 29
Phoenix 1.8.9
```

Install the Phoenix generator if needed:

```bash
mix archive.install hex phx_new --force
```

## Setup

```bash
mix setup
git config core.hooksPath scripts/git-hooks
cp .env.example .env
```

This fetches dependencies, installs git hooks, installs asset tools, compiles the app, and builds assets.

## Environment

Local `.env` files are loaded automatically when present:

```bash
cp .env.example .env
```

Set LLM API variables:

```bash
OPENAI_API_KEY="sk-..."
OPENAI_BASE_URL="https://jiran-llm.algorix.services/v1"
OPENAI_MODEL="claude-sonnet-5"
```

Runtime config reads these values from application config:

```elixir
Application.get_env(:office_security_center, :openai)
```

Run a local completion smoke test after setting `OPENAI_API_KEY`:

```bash
mix run -e 'IO.puts OfficeSecurityCenter.LLM.ChatClient.complete!("안녕. 한 문장으로 답해줘")'
```

## Git Hooks

Format and lint checks run before commit:

```bash
git config core.hooksPath scripts/git-hooks
```

The pre-commit hook runs:

```bash
mix format --check-formatted
MIX_ENV=dev mix deps.unlock --check-unused
elixir scripts/spec_check.exs --docs docs
```

## Run Locally

```bash
mix phx.server
```

Open:

```bash
open http://localhost:4000
```

Or run inside IEx:

```bash
iex -S mix phx.server
```

## Checks

Run local quality checks:

```bash
mix format --check-formatted
MIX_ENV=dev mix deps.unlock --check-unused
elixir scripts/spec_check.exs --docs docs
MIX_ENV=test mix compile --warnings-as-errors
MIX_ENV=test mix test
```

## Assets

Development build:

```bash
mix assets.build
```

Production build:

```bash
MIX_ENV=prod mix assets.deploy
```

## Production Env Vars

Generate a secret:

```bash
mix phx.gen.secret
```

Set required runtime variables:

```bash
export SECRET_KEY_BASE="replace-with-generated-secret"
export PHX_HOST="your-domain.example"
export PORT="4000"
export PHX_SERVER="true"
```

Optional:

```bash
export DNS_CLUSTER_QUERY=""
export OPENAI_API_KEY="sk-..."
export OPENAI_BASE_URL="https://jiran-llm.algorix.services/v1"
export OPENAI_MODEL="claude-sonnet-5"
```

The release also loads `.env` automatically. For the jiranton server, place it here:

```bash
ssh jiranton 'sudo install -m 600 -o root -g root /dev/null /opt/office-security-center/.env'
ssh jiranton 'sudoedit /opt/office-security-center/.env'
```

Example production `.env`:

```bash
OPENAI_API_KEY="sk-..."
OPENAI_BASE_URL="https://jiran-llm.algorix.services/v1"
OPENAI_MODEL="claude-sonnet-5"
```

## Deploy With Mix Release

Build a release locally:

```bash
MIX_ENV=prod mix deps.get --only prod
MIX_ENV=prod mix compile
MIX_ENV=prod mix assets.deploy
MIX_ENV=prod mix release
```

Start the release:

```bash
SECRET_KEY_BASE="$(mix phx.gen.secret)" \
PHX_HOST="localhost" \
PORT="4000" \
PHX_SERVER="true" \
_build/prod/rel/office_security_center/bin/office_security_center start
```

Check locally:

```bash
curl -I http://localhost:4000
```

## GitHub Actions CI/CD

Tests run on every push to `main` and every pull request:

```bash
.github/workflows/ci.yml
```

On `main` pushes, the deploy job builds a production release and deploys it to:

```bash
https://hackathon.company-intelligence.org/
```

Required repository secrets:

```bash
JIRANTON_HOST=54.95.131.82
JIRANTON_USER=ubuntu
JIRANTON_SSH_PORT=22
JIRANTON_SSH_KEY=<private SSH key that can login to jiranton>
```

Set them with GitHub CLI:

```bash
gh secret set JIRANTON_HOST --body "54.95.131.82"
gh secret set JIRANTON_USER --body "ubuntu"
gh secret set JIRANTON_SSH_PORT --body "22"
gh secret set JIRANTON_SSH_KEY < /path/to/private/key
```

The remote deploy script is:

```bash
scripts/deploy/jiranton_remote_deploy.sh
```

It uploads releases to:

```bash
/opt/office-security-center/incoming
```

It installs releases under:

```bash
/opt/office-security-center/releases
```

Deployment safeguards:

```bash
KEEP_RELEASES=5
MIN_FREE_MB=1024
```

The deploy script takes a lock, checks disk space, extracts into a staging directory,
switches `/opt/office-security-center/current` atomically, health-checks the new
release, rolls back on failure, and removes old releases after a successful deploy.

It manages:

```bash
/etc/office-security-center.env
/etc/systemd/system/office-security-center.service
/etc/nginx/sites-available/office-security-center
```

Useful server checks:

```bash
ssh jiranton 'sudo systemctl status office-security-center --no-pager'
ssh jiranton 'sudo journalctl -u office-security-center -n 100 --no-pager'
ssh jiranton 'sudo nginx -t'
curl -I https://hackathon.company-intelligence.org/
```
