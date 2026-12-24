#!/usr/bin/env bash
# Make the Google Cloud project and the robot account that publish.py uses, or find the ones that
# are there (a second Mac, or a run that stopped). Safe to repeat. No key file is made.
#
#   gcloud auth login
#   tools/release/make_robot.sh
#
# The address of the robot goes to ~/.config/mukihylly-release/play-service-account.
set -euo pipefail

DIR="$HOME/.config/mukihylly-release"
owner="$(gcloud config get-value account 2>/dev/null)"
[ -n "$owner" ] || { echo "Sign in first: gcloud auth login" >&2; exit 1; }

project="$(gcloud projects list --filter='projectId:mukihylly-release-*' --format='value(projectId)')"
if [ "$(printf '%s\n' "$project" | wc -l)" -gt 1 ]; then
  printf 'More than one project, remove the wrong one first:\n%s\n' "$project" >&2
  exit 1
fi
if [ -z "$project" ]; then
  project="mukihylly-release-$(openssl rand -hex 3)"
  gcloud projects create "$project" --name="Mukihylly release"
fi
robot="publisher@$project.iam.gserviceaccount.com"

gcloud services enable androidpublisher.googleapis.com iamcredentials.googleapis.com --project="$project"
if [ -z "$(gcloud iam service-accounts list --project="$project" --filter="email=$robot" --format='value(email)')" ]; then
  gcloud iam service-accounts create publisher --project="$project" --display-name="Mukihylly publisher"
fi

# A new account can be unknown to Google for a minute or so.
tries=0
until gcloud iam service-accounts add-iam-policy-binding "$robot" --project="$project" \
  --role=roles/iam.serviceAccountTokenCreator --member="user:$owner" >/dev/null; do
  tries=$((tries + 1))
  if [ "$tries" -ge 6 ]; then echo "Google still refuses. Run this again in some minutes." >&2; exit 1; fi
  echo "Google does not know the new account yet. Trying again in 20 seconds."
  sleep 20
done

umask 077
mkdir -p "$DIR"
printf '%s\n' "$robot" > "$DIR/play-service-account"
echo "The robot is ready. Its address, for the invitation in the Play Console:"
echo "$robot"
