# PwEevee landing page

The single page served at the project's domain, kept deliberately **offline**: there is no deploy step, no
GitHub Pages workflow and no hosting configuration in the repository, so the site stays down until it is
published by hand. It is not the v4 website and does not restore the retired v3 one.

- `index.html` is the whole page — one file, no build, no package install.
- `icon.png` is the app icon the page and its favicon use.
- Serve the directory with any static file server (`python3 -m http.server`) to look at it locally.

Copying this directory to the website docroot is all it takes to put it up. It states the current build
(3.5.7-alpha on Spotify 9.1.90), points every download at
[GitHub Releases](https://github.com/codeboy2012/PwEevee/releases), and carries the GPL-3.0 terms in its
footer rather than the old commercial-use policy.
