// A JavaScript port of AEGIS/Core MessageChecker for the browser preview only.
// Rules and lists come from rules.js, generated from the Swift sources.
(function (root) {
  const R = root.AEGIS_RULES;
  const WEIGHT = { urgency: 1, impersonation: 1, link: 1, callback: 1, prize: 1, payment: 2, secrecy: 2, threat: 2, credentials: 3, remoteAccess: 3 };
  const SIGN_WEIGHT = { hiddenDestination: 3, borrowedName: 3, lookalikeName: 3, disguisedLetters: 3, rawNumbers: 3, shortened: 1, manyParts: 1 };
  const compiled = R.rules.map(([k, p]) => [k, new RegExp(p, "i")]);
  const linkCue = new RegExp(R.linkCue, "i");

  function normalized(raw) {
    let t = raw.slice(0, 5000).normalize("NFKC"), out = "";
    for (const ch of t) {
      if ("’‘ʼ".includes(ch)) out += "'";
      else if (/[\u061C\u202A-\u202E\u2066-\u2069​-‏⁠﻿­]/.test(ch)) continue;
      else if ("\n\r\t  ".includes(ch)) out += " ";
      else out += ch;
    }
    return out;
  }

  function cues(raw) {
    const text = normalized(raw), found = {};
    for (const [kind, rx] of compiled) {
      if (found[kind]) continue;
      const m = text.match(rx);
      if (m) found[kind] = m[0].trim();
    }
    const l = text.match(linkCue);
    if (l) found.link = l[0];
    return R.order.filter(k => found[k]).map(k => ({ kind: k, quote: found[k] }));
  }

  const fold = s => s.replace(/[0134578@]/g, c => ({ "0": "o", "1": "l", "3": "e", "4": "a", "5": "s", "7": "t", "8": "b", "@": "a" })[c]).replace(/rn/g, "m").replace(/vv/g, "w");
  function distance(a, b) {
    if (Math.abs(a.length - b.length) > 2) return 99;
    let row = Array.from({ length: b.length + 1 }, (_, i) => i);
    for (let i = 1; i <= a.length; i++) {
      let prev = row[0]; row[0] = i;
      for (let j = 1; j <= b.length; j++) { const s = row[j]; row[j] = Math.min(row[j] + 1, row[j - 1] + 1, prev + (a[i - 1] === b[j - 1] ? 0 : 1)); prev = s; }
    }
    return row[b.length];
  }
  const isOwn = (host, o) => o.domains.some(d => host === d || host.endsWith("." + d));
  function registrable(labels) {
    const n = labels.length;
    if (n >= 3 && R.twoPart.includes(labels.slice(n - 2).join("."))) return labels.slice(n - 3).join(".");
    return labels.slice(n - 2).join(".");
  }
  const isLetters = s => /^\p{L}+$/u.test(s);

  function analyze(word) {
    if (word.length > 2000 || !word.includes(".")) return null;
    let rest = word, hasScheme = false;
    const s = rest.indexOf("://");
    if (s >= 0) { if (!["http", "https"].includes(rest.slice(0, s).toLowerCase())) return null; rest = rest.slice(s + 3); hasScheme = true; }
    const endIdx = rest.search(/[\/?#\\]/), end = endIdx < 0 ? rest.length : endIdx;
    const authority = rest.slice(0, end), hasPath = end !== rest.length, findings = [];
    let hostPart = authority;
    const at = authority.lastIndexOf("@");
    if (at >= 0) { if (!hasScheme && !hasPath) return null; hostPart = authority.slice(at + 1); findings.push({ sign: "hiddenDestination", detail: `The text after the @ sign reads ${hostPart.toLowerCase()}.` }); }
    const colon = hostPart.lastIndexOf(":");
    if (colon >= 0 && /^\d*$/.test(hostPart.slice(colon + 1))) hostPart = hostPart.slice(0, colon);
    const host = hostPart.toLowerCase().replace(/^\.+|\.+$/g, "");
    const labels = host.split(".");
    if (labels.length < 2 || !labels.every(l => l && l.length <= 63)) return null;
    const ending = labels[labels.length - 1];
    const isNumbers = labels.length === 4 && labels.every(l => /^\d{1,3}$/.test(l));
    if (!isNumbers) {
      if (!(isLetters(ending) || ending.startsWith("xn--")) || ending.length < 2 || R.notAddresses.includes(ending)) return null;
      const explicit = hasScheme || host.startsWith("www.") || hasPath;
      if (!(explicit || R.common.includes(ending) || /[^\x00-\x7F]/.test(ending))) return null;
      if (!(explicit || labels.slice(0, -1).some(l => l.length >= 2))) return null;
    }
    const destination = isNumbers ? host : registrable(labels);
    const prefix = host.length > destination.length ? host.slice(0, host.length - destination.length) : "";
    const original = word.replace(/^[.,]+|[.,]+$/g, "");
    if (isNumbers) findings.push({ sign: "rawNumbers", detail: `The address includes ${host}.` });
    if (host.includes("xn--") || /[^\x00-\x7F]/.test(host)) findings.push({ sign: "disguisedLetters", detail: "The name includes international characters or their encoded form." });
    if (R.shorteners.includes(host)) findings.push({ sign: "shortened", detail: `${host} is commonly used to shorten addresses.` });
    if (labels.length >= 5) findings.push({ sign: "manyParts", detail: `It has ${labels.length} parts separated by dots.` });
    let borrowed = null;
    if (!isNumbers) for (const o of R.orgs) {
      if (isOwn(host, o)) continue;
      for (const label of labels.slice(0, -1)) {
        const joined = label.replace(/-/g, "");
        if (label.split("-").some(w => o.tokens.includes(w)) || o.tokens.some(t => t.length >= 6 && joined.startsWith(t))) { borrowed = o.name; break; }
      }
      if (borrowed) break;
    }
    if (borrowed) findings.push({ sign: "borrowedName", detail: `The text mentions ${borrowed}. AEGIS does not recognize ${destination} as one of its addresses.` });
    else if (!isNumbers) {
      const name = destination.split(".")[0];
      outer: for (const o of R.orgs) {
        if (isOwn(destination, o)) continue;
        for (const w of name.split("-")) for (const t of o.tokens) {
          if (t.length >= 4 && w !== t && (fold(w) === t || (t.length >= 6 && distance(w, t) === 1))) {
            findings.push({ sign: "lookalikeName", detail: `${destination} has similar spelling to ${o.name}.` }); break outer;
          }
        }
      }
    }
    return { original, prefix, destination, findings, weight: Math.max(0, ...findings.map(f => SIGN_WEIGHT[f.sign])) };
  }

  function links(raw) {
    const text = normalized(raw), rx = /(?:[a-z][a-z0-9+.-]*:\/\/)?[^\s<>"'()\[\]{}]*[^\s<>"'()\[\]{}.,!?;:]/gi, seen = new Set(), candidates = new Set(), out = [];
    for (const m of text.matchAll(rx)) {
      if (out.length >= 8) break;
      if (!m[0].includes(".") || candidates.has(m[0])) continue;
      candidates.add(m[0]);
      const a = analyze(m[0]);
      if (a && !seen.has(a.original.toLowerCase())) { seen.add(a.original.toLowerCase()); out.push(a); }
    }
    return out;
  }

  const LEVELS = ["noSignsFound", "worthChecking", "strongSigns", "manyStrongSigns"];
  const level = s => s < 1 ? 0 : s <= 2 ? 1 : s <= 5 ? 2 : 3;
  function assess(raw) {
    const c = cues(raw), l = links(raw);
    const score = c.reduce((t, x) => t + WEIGHT[x.kind], 0) + Math.max(0, ...l.map(x => x.weight));
    const i = level(score);
    return { text: normalized(raw), truncated: raw.length > 5000, cues: c, links: l, score, level: i, concern: LEVELS[i],
             title: R.concernTitles[LEVELS[i]], advice: R.concernAdvice[LEVELS[i]] };
  }
  root.AEGISChecker = { assess, analyze, links, cues };
})(typeof window !== "undefined" ? window : globalThis);
