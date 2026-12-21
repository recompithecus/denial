// 11 Token reference: the frame only. assets/tokens.js fills it from
// shell-tokens.json and app-tokens.json when the page loads, so no value is
// written into the HTML.

/// [folded]: the groups start closed (inside the sheet, where 1,000 open
/// rows would bury what follows); the filter opens the groups it hits.
String tokenSection({bool folded = false}) => '''
<section class="card wide tref" id="token-ref" aria-labelledby="h-11"${folded ? ' data-folded' : ''}>
  <h2 id="h-11"><span class="index">11</span>Token reference</h2>
  <div class="tbar">
    <input class="tfilter" type="search" placeholder="Filter by path or value" aria-label="Filter tokens by path or value">
    <label class="tonlyl"><input class="tonly" type="checkbox"> Only where the themes differ</label>
    <span class="tshown" aria-live="polite"></span>
  </div>
  <div class="tbody"><p class="tnote">Loading shell-tokens.json and app-tokens.json…</p></div>
</section>''';
