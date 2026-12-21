// The sheet's two switches (theme, appearance) and the demos' pause. The
// choice is kept in the address, so a link shows what you saw.
(function () {
  const root = document.documentElement;
  const params = new URLSearchParams(location.hash.slice(1));
  const prefersLight = matchMedia('(prefers-color-scheme: light)').matches;
  const state = {
    mode: params.get('theme') || 'both',
    appearance: params.get('appearance') || (prefersLight ? 'light' : 'dark'),
  };
  function apply() {
    root.dataset.mode = state.mode;
    root.dataset.appearance = state.appearance;
    for (const [name, value] of Object.entries({ mode: state.mode, appearance: state.appearance })) {
      const input = document.querySelector(`input[name=${name}][value="${value}"]`);
      if (input) input.checked = true;
    }
    history.replaceState(null, '', `#theme=${state.mode}&appearance=${state.appearance}`);
  }
  document.addEventListener('change', (event) => {
    const input = event.target;
    if (input.name === 'mode' || input.name === 'appearance') {
      state[input.name] = input.value;
      apply();
    }
  });
  const play = document.querySelector('.toggle-play');
  if (play) {
    play.addEventListener('click', () => {
      const paused = root.classList.toggle('paused');
      play.setAttribute('aria-pressed', String(paused));
      play.textContent = paused ? 'Play the demos' : 'Pause the demos';
    });
  }
  apply();
})();
