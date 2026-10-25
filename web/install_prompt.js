(() => {
  'use strict';
  const dismissalKey = 'mane-install-prompt-dismissed';
  let deferredPrompt = null;
  let banner = null;
  let installed = false;
  let busy = false;
  const standalone = () => installed ||
    window.matchMedia('(display-mode: standalone)').matches ||
    window.matchMedia('(display-mode: fullscreen)').matches ||
    navigator.standalone === true;
  const dismissed = () => {
    try { return sessionStorage.getItem(dismissalKey) === 'yes'; }
    catch (_) { return false; }
  };
  const hide = (remember = false) => {
    if (remember) {
      try { sessionStorage.setItem(dismissalKey, 'yes'); } catch (_) { /* Storage may be unavailable. */ }
    }
    if (banner) banner.remove();
    banner = null;
  };
  const ios = /iPad|iPhone|iPod/.test(navigator.userAgent) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  const instructions = () => {
    if (ios) {
      return /CriOS|FxiOS|EdgiOS|OPiOS/.test(navigator.userAgent)
        ? 'Abra este site no Safari. Toque em Compartilhar e depois em Adicionar à Tela de Início.'
        : 'No Safari, toque em Compartilhar e depois em Adicionar à Tela de Início. Confirme em Adicionar.';
    }
    if (/Android/.test(navigator.userAgent)) {
      return 'No Chrome, abra o menu ⋮ e procure Instalar aplicativo ou Adicionar à tela inicial. Se estiver dentro de outro app, abra este site no Chrome.';
    }
    return 'No Chrome ou Edge, procure o ícone de instalação na barra de endereço ou a opção Instalar no menu do navegador. Se a opção não aparecer, use um navegador compatível.';
  };
  const updateButton = () => {
    if (!banner) return;
    banner.querySelector('[data-install-action]').textContent = deferredPrompt ? 'Instalar' : 'Como instalar';
  };
  const show = () => {
    if (standalone() || dismissed() || banner) return;
    const appName = document.querySelector('meta[name="application-name"]')?.content || 'Mané Delivery';
    banner = document.createElement('section');
    banner.className = 'mane-install-banner';
    banner.setAttribute('role', 'region');
    banner.setAttribute('aria-label', 'Instalar aplicativo');
    banner.innerHTML = `
      <img class="mane-install-icon" src="icons/Icon-192.png" alt="" width="48" height="48">
      <div class="mane-install-content">
        <strong data-install-title></strong>
        <p>Tenha um atalho na sua tela inicial para acessar com facilidade.</p>
        <p data-install-help hidden aria-live="polite"></p>
        <div class="mane-install-actions">
          <button type="button" data-install-action>Como instalar</button>
          <button type="button" data-install-dismiss>Agora não</button>
        </div>
      </div>`;
    banner.querySelector('[data-install-title]').textContent = `Instale o ${appName}`;
    banner.querySelector('[data-install-dismiss]').addEventListener('click', () => hide(true));
    banner.querySelector('[data-install-action]').addEventListener('click', async () => {
      if (busy) return;
      const help = banner.querySelector('[data-install-help]');
      if (!deferredPrompt) {
        help.textContent = instructions();
        help.hidden = false;
        return;
      }
      const prompt = deferredPrompt;
      deferredPrompt = null;
      busy = true;
      const button = banner.querySelector('[data-install-action]');
      button.disabled = true;
      try {
        await prompt.prompt();
        await prompt.userChoice;
        hide(true);
      } catch (_) {
        if (banner) {
          help.textContent = instructions();
          help.hidden = false;
        }
      } finally {
        busy = false;
        button.disabled = false;
        updateButton();
      }
    });
    document.body.appendChild(banner);
    updateButton();
  };
  window.addEventListener('beforeinstallprompt', (event) => {
    event.preventDefault();
    deferredPrompt = event;
    updateButton();
  });
  window.addEventListener('appinstalled', () => {
    installed = true;
    deferredPrompt = null;
    hide(true);
  });
  const mode = window.matchMedia('(display-mode: standalone)');
  if (mode.addEventListener) mode.addEventListener('change', () => {
    if (standalone()) hide();
  });
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', show, { once: true });
  } else show();
})();
