# Lift & Serve: self-hosted install

Files: index.html, manifest.webmanifest, sw.js, icon-180.png, icon-192.png, icon-512.png

## Put it on GitHub Pages (free, about 5 minutes)
1. On github.com, create a new public repository, e.g. `lift-serve`.
2. Upload all six files to the repository root (Add file > Upload files > Commit).
3. Settings > Pages > Build and deployment: Source "Deploy from a branch", Branch `main`, folder `/ (root)`, Save.
4. After a minute the app is live at https://elguillejr.github.io/lift-serve/

## Add it to your iPhone
Open that URL in Safari > Share > Add to Home Screen. It opens full screen,
works offline at the gym, and keeps your log on the phone.

## Moving data
Stats tab > Export backup, then Import backup on the other copy.
The Claude-hosted version and this one keep separate logs until you do that.

## Updating
Replace index.html and change VERSION in sw.js (e.g. lift-serve-v2) so phones pick up the new copy.
