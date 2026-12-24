# Publishing a new version

One command sends a version to the closed test on Google Play and puts the same version on
[GitHub Releases](https://github.com/kxzl/mukihylly/releases), for phones without Google Play. It never touches
production.

## Every time

1. In a pull request: raise the version in `pubspec.yaml`, both parts (`0.2.0+2025` becomes `0.2.1+2026`), and write
   what is new in `tools/release/notes/0.2.1.txt`, in English and Norwegian, at most 500 characters each. Copy the form
   of the file before it.
2. When it is merged and the checks on main are green, look at what will happen. Nothing is sent:

       cd ~/git/mukihylly/.claude/worktrees/release && git fetch origin && git checkout --detach origin/main && tools/release/publish.py --dry-run

3. Publish:

       tools/release/publish.py

It ends with `Published:` and the link. Testers get the version when Google is done with its review, which can take from
hours to some days. The file on GitHub is there at once.

If it stops, it says `STOPPED:` and why. Run **only the command in step 3** again. It goes on where it was, also when main
has moved on. It never builds a version twice that Google Play already has.

| It says | Do this |
|---|---|
| Google has not made the APK yet | Run it again in an hour. |
| changes are in review | Wait, or replace the version in review: `tools/release/publish.py --cancel-review` |
| installer check | Step 1 under "Once" was not done before the upload. Do it, raise the version, publish again. |
| The caller does not have permission | Step 5 under "Once". A new permission can take some hours to work. |
| cannot be sent for review automatically | Google refused an earlier change. Open the Play Console, it says what to fix. |

## What the command does

It stops unless the checkout is clean and is the newest main, the checks on that commit have passed on the server and on
GitHub, and the version is new. It builds the bundle (`tools/release/build_aab.sh`), uploads it to the closed track
`alpha`, and fetches the APK that Google makes from it. It checks that the APK is the right version, has Google's
signature and has no installer check. Then it makes the GitHub release with the APK and its SHA-256.

The APK has the same signature as the app on Google Play, so people can switch between the two and keep their mugs.
Never put an APK there that was built on the Mac: it has another signature, and people would have to remove the app, and
lose what is in it, to change.

Tests, with a fake Google and a fake GitHub: `python3 -m unittest discover -s tools/release`

## Once

1. **Turn the installer check off.** Open https://play.google.com/console/ , choose Mukihylly, then **Protected with
   Play** in the left menu, and find **Automatic protection**. Right: it is off (**Installer check: off**). If it is on:
   **Manage**, turn it off, save. With it on, the APK outside Google Play only says "Get this app from Play". Keep
   Play App Signing on. A change works for the next upload, not for versions that are already there.
2. Install Google's command line tool and sign in with the Google account that owns the app. A browser opens:

       brew install --cask gcloud-cli
       gcloud auth login

3. Open https://console.cloud.google.com/ once and accept the terms if it asks. No payment card is needed.
4. Make the project and the robot account. Paste all of it at once:

       P=mukihylly-release-$(openssl rand -hex 3)
       R=publisher@$P.iam.gserviceaccount.com
       gcloud projects create $P --name="Mukihylly release" &&
       gcloud services enable androidpublisher.googleapis.com iamcredentials.googleapis.com --project=$P &&
       gcloud iam service-accounts create publisher --project=$P --display-name="Mukihylly publisher" &&
       gcloud iam service-accounts add-iam-policy-binding $R --project=$P --role=roles/iam.serviceAccountTokenCreator --member="user:$(gcloud config get-value account)" &&
       (umask 077 && printf '%s\n' "$R" > ~/.config/mukihylly-release/play-service-account) &&
       echo "Invite this address in the next step: $R"

5. Open https://play.google.com/console/developers/users-and-permissions , press **Invite new users** and paste the
   address from step 4. Under **App permissions** add Mukihylly only, and tick these two: **View app information
   (read-only)** and **Release apps to testing tracks**. Leave **Account permissions** empty. Press **Invite user**.
   Right: the robot is in the list with access to 1 app, and nothing about production.
6. Make a token that can only read the checks. Open https://git.k8s.slob.no/user/settings/applications , name it
   `mukihylly-release`, set **repository** to **Read** and the rest to no access, press **Generate token**, and copy it.
   Then run this and paste the token in the window:

       (umask 077 && osascript -e 'text returned of (display dialog "Forgejo token, read only" default answer "" with hidden answer)' > ~/.config/mukihylly-release/forgejo-read.token)

7. The first time, publish with `tools/release/publish.py --draft`. It only makes a draft that nobody gets. Look at it
   under **Test and release > Testing > Closed testing**. If it looks right, run the command again without `--draft`.

There is no key file for Google on the Mac. The command asks for a pass that lasts 15 minutes, through your sign-in.
To shut the robot out: remove it in Users and permissions. To sign the Mac out: `gcloud auth revoke`.

In `~/.config/mukihylly-release/`: the upload key, the robot's address, the read token, and `releases/`, which remembers
which commit each version was built from. The password of the upload key is in `android/key.properties` in the worktree
`release`. Do not remove that worktree before that file is in your password manager.

## Undo

**Google Play:** open https://play.google.com/console/ , Mukihylly, **Test and release > Testing > Closed testing**, the
track, tab **Releases**, then **Manage rollout > Halt rollout**. New testers then get the version before it. Phones that have the new one keep it, because
Android does not install an older version over a newer one. Repair it with a new version that has a higher number.
([Google's page](https://support.google.com/googleplay/android-developer/answer/16285429))

**GitHub:** hide the release (people cannot see or download it, and you can bring it back):

    gh release edit v0.2.1 -R kxzl/mukihylly --draft=true

Or remove it and its tag for good:

    gh release delete v0.2.1 -R kxzl/mukihylly --cleanup-tag

People who have the file keep it. Use a new version number next time, not the same one again.
