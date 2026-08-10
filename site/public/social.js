// site/public/social.js — social/counts progressive enhancement.
// ES module: the browser loads it via <script type="module">; node imports the
// pure helpers for tests. Nothing here touches the DOM at import time.

export function parseCode(attr) {
  const m = /^https?:\/\/([^.]+)\.goatcounter\.com/.exec(attr ?? '');
  const code = m && m[1];
  return code && code !== 'CODE' ? code : null;
}

export function gcCounterUrl(code, path) {
  return `https://${code}.goatcounter.com/counter/${encodeURIComponent(path)}.json`;
}
