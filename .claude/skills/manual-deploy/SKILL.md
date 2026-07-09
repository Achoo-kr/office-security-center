---
name: manual-deploy
description: Manually deploy the Office Sense Phoenix release to the jiranton server and verify https://hackathon.company-intelligence.org/. Use only when the user explicitly asks for a production manual deploy, a GitHub Actions deploy is stuck, or production verification is required after pushing main.
disable-model-invocation: true
---

# Manual Deploy

Use this skill to deploy an already committed and pushed `main` revision of Office Sense to `jiranton`. Do not deploy uncommitted local changes, do not print secrets, and do not bypass the remote deploy script's disk-space, lock, health-check, rollback, or release-retention safeguards.

## Preconditions

- Work from the repository root.
- Confirm the user explicitly asked for a production manual deploy.
- Confirm `ssh jiranton` works.
- Confirm the release commit is on `origin/main`.
- Keep `KEEP_RELEASES=5` and `MIN_FREE_MB=1024` unless the user explicitly changes them.
- Never echo `OPENAI_API_KEY`, `SECRET_KEY_BASE`, private keys, or `.env` contents. When checking secrets, print only `<set>`, `<empty>`, `present`, or `missing`.

## Local Gate

Run these checks before deploying:

```bash
git status --short
git branch --show-current
git fetch origin main
git rev-list --left-right --count HEAD...origin/main
scripts/git-hooks/pre-commit
MIX_ENV=test mix compile --warnings-as-errors
MIX_ENV=test mix test
```

Stop if the worktree is dirty, the branch is not `main`, or the current commit is not pushed to `origin/main`, unless the user explicitly asks you to commit and push first.

## Deploy

Use the existing remote deploy script; do not replace it with an ad hoc restart. This builds the release in `/tmp/office-security-center-build`, writes an incoming tarball, and lets `scripts/deploy/jiranton_remote_deploy.sh` perform the atomic switch and rollback handling.

```bash
deploy_sha="$(git rev-parse HEAD)"
release_id="manual-$(git rev-parse --short HEAD)"

ssh jiranton "set -eu
if [ ! -d /tmp/office-security-center-build/.git ]; then
  rm -rf /tmp/office-security-center-build
  git clone git@github.com:IamGroooooot/office-security-center.git /tmp/office-security-center-build
fi
cd /tmp/office-security-center-build
git fetch origin main
git checkout -B main origin/main
actual_sha=\$(git rev-parse HEAD)
test \"\${actual_sha}\" = \"${deploy_sha}\"
MIX_ENV=prod mix deps.get --only prod
MIX_ENV=prod mix assets.deploy
MIX_ENV=prod mix release --overwrite
sudo install -d -m 755 -o ubuntu -g ubuntu /opt/office-security-center/incoming
tar -czf /opt/office-security-center/incoming/office_security_center-${release_id}.tar.gz -C _build/prod/rel office_security_center
cp scripts/deploy/jiranton_remote_deploy.sh /opt/office-security-center/incoming/jiranton_remote_deploy-${release_id}.sh
sudo KEEP_RELEASES=5 MIN_FREE_MB=1024 bash /opt/office-security-center/incoming/jiranton_remote_deploy-${release_id}.sh /opt/office-security-center/incoming/office_security_center-${release_id}.tar.gz ${release_id} hackathon.company-intelligence.org 4000 ubuntu
rm -f /opt/office-security-center/incoming/jiranton_remote_deploy-${release_id}.sh
"
```

If the command fails after switching releases, the remote script attempts rollback and prints service diagnostics. Do not manually edit `/opt/office-security-center/current` unless the user asks for emergency recovery.

## Verify

Verify service state, current release, runtime env presence, disk space, and the public URL:

```bash
ssh jiranton 'set -eu
printf "SERVICE="; sudo systemctl is-active office-security-center
printf "CURRENT="; readlink -f /opt/office-security-center/current
printf "ENV_KEYS\n"; sudo awk -F= "/^(OFFICE_SECURITY_CENTER_DOTENV_DIR|OPENAI_API_KEY|OPENAI_BASE_URL|OPENAI_MODEL)=/ { if (\$2 == \"\") print \$1 \"=<empty>\"; else print \$1 \"=<set>\" }" /etc/office-security-center.env
printf "BASE_DOTENV="; if [ -f /opt/office-security-center/.env ]; then echo present; else echo missing; fi
printf "DISK\n"; df -h /opt/office-security-center /tmp
'

curl -fsS -D /tmp/office-sense-public-headers.txt https://hackathon.company-intelligence.org/ -o /tmp/office-sense-public.html
rg -n "Office Sense|Outside|Inside" /tmp/office-sense-public.html
```

For browser-level verification, use `agent-browser` when available:

```bash
SESSION="$(agent-browser session id --scope worktree --prefix office-sense-verify)"
agent-browser --session "${SESSION}" open https://hackathon.company-intelligence.org/
agent-browser --session "${SESSION}" wait --text "Office Sense"
agent-browser --session "${SESSION}" snapshot -i
agent-browser --session "${SESSION}" close
```

Report the deployed SHA, service status, current release path, public URL status, and any remaining risk. Do not include secret values.
