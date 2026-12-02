
/*
 * Farmácia Estoque - autenticação Supabase
 */
(() => {
  'use strict';

  const config = window.SUPABASE_CONFIG;
  const supabaseLib = window.supabase;

  if (!config?.url || !config?.anonKey || !supabaseLib?.createClient) {
    console.error('Supabase não inicializado. Confira js/config.js e o SDK no index.html.');
    return;
  }

  const client = supabaseLib.createClient(config.url, config.anonKey, {
    auth: {
      persistSession: true,
      autoRefreshToken: true,
      detectSessionInUrl: true
    }
  });

  window.supabaseClient = client;

  // Elementos da tela
  const authScreen = document.getElementById('auth-screen');
  const appScreen = document.getElementById('app-screen');
  const loginForm = document.getElementById('login-form');
  const registerForm = document.getElementById('register-form');
  const loginTab = document.getElementById('login-tab');
  const registerTab = document.getElementById('register-tab');
  const authMessage = document.getElementById('auth-message');
  const appMessage = document.getElementById('app-message');
  const userEmail = document.getElementById('user-email');
  const logoutButton = document.getElementById('logout-button');

  // Exibir mensagens
  function showMessage(element, text, isError = false) {
    if (!element) return;

    element.textContent = text;
    element.classList.toggle('error', isError);
    element.classList.toggle('success', !isError && Boolean(text));
  }

  // Mostrar formulário de login
  function switchToLogin() {
    loginForm?.classList.remove('hidden');
    registerForm?.classList.add('hidden');

    loginTab?.classList.add('active');
    registerTab?.classList.remove('active');

    showMessage(authMessage, '');
  }

  // Mostrar formulário de cadastro
  function switchToRegister() {
    loginForm?.classList.add('hidden');
    registerForm?.classList.remove('hidden');

    loginTab?.classList.remove('active');
    registerTab?.classList.add('active');

    showMessage(authMessage, '');
  }

  // Mostrar sistema após autenticação
  function showApp(user) {
    authScreen?.classList.add('hidden');
    appScreen?.classList.remove('hidden');

    if (userEmail) {
      userEmail.textContent = user?.email || '';
    }

    showMessage(appMessage, 'Login realizado. Sistema conectado.');
  }

  // Mostrar tela de login
  function showAuth() {
    appScreen?.classList.add('hidden');
    authScreen?.classList.remove('hidden');

    switchToLogin();
  }

  // Bloquear botão enquanto processa
  function setFormBusy(form, busy) {
    const button = form?.querySelector('button[type="submit"]');

    if (!button) return;

    button.disabled = busy;

    if (busy) {
      button.dataset.originalText ||= button.textContent.trim();
      button.textContent = 'Aguarde...';
    } else {
      button.textContent = button.dataset.originalText || 'Enviar';
    }
  }

  // Alternar abas
  loginTab?.addEventListener('click', switchToLogin);
  registerTab?.addEventListener('click', switchToRegister);

  // LOGIN
  loginForm?.addEventListener('submit', async (event) => {
    event.preventDefault();

    showMessage(authMessage, 'Verificando seus dados...');
    setFormBusy(loginForm, true);

    const email = document.getElementById('login-email')?.value.trim();
    const password = document.getElementById('login-password')?.value;

    try {
      const { data, error } =
        await client.auth.signInWithPassword({
          email,
          password
        });

      if (error) throw error;

      showMessage(authMessage, 'Login efetuado com sucesso!');
      showApp(data.user);

      loginForm.reset();

    } catch (error) {
      console.error('Falha no login:', error);

      let message = error?.message ||
        'Não foi possível entrar. Confira os dados e tente novamente.';

      if (/invalid login credentials/i.test(message)) {
        message = 'E-mail ou senha incorretos. Confira também se o usuário foi criado neste projeto Supabase.';
      } else if (/email not confirmed/i.test(message)) {
        message = 'Seu e-mail ainda não foi confirmado. Confirme o e-mail ou ajuste a confirmação no Supabase Auth.';
      } else if (/fetch/i.test(message)) {
        message = 'Não foi possível conectar ao Supabase. Confira sua internet e a URL do projeto.';
      }

      showMessage(authMessage, message, true);

    } finally {
      setFormBusy(loginForm, false);
    }
  });

  // CADASTRO
  registerForm?.addEventListener('submit', async (event) => {
    event.preventDefault();

    showMessage(authMessage, 'Criando sua conta...');
    setFormBusy(registerForm, true);

    const email = document.getElementById('register-email')?.value.trim();
    const password = document.getElementById('register-password')?.value;

    try {
      const { data, error } = await client.auth.signUp({
        email,
        password
      });

      if (error) throw error;

      if (data.session && data.user) {
        showMessage(authMessage, 'Conta criada com sucesso!');
        showApp(data.user);
      } else {
        showMessage(
          authMessage,
          'Conta criada. Verifique seu e-mail para confirmar o cadastro antes de entrar.'
        );

        switchToLogin();
      }

      registerForm.reset();

    } catch (error) {
      console.error('Falha no cadastro:', error);

      showMessage(
        authMessage,
        error?.message || 'Não foi possível criar a conta. Tente novamente.',
        true
      );

    } finally {
      setFormBusy(registerForm, false);
    }
  });

  // SAIR DO SISTEMA
  logoutButton?.addEventListener('click', async () => {
    logoutButton.disabled = true;

    try {
      const { error } = await client.auth.signOut();

      if (error) throw error;

      showAuth();

    } catch (error) {
      console.error('Erro ao sair:', error);

      showMessage(
        appMessage,
        error?.message || 'Não foi possível encerrar a sessão.',
        true
      );

    } finally {
      logoutButton.disabled = false;
    }
  });

  // RESTAURAR SESSÃO
  async function restoreSession() {
    try {
      const { data, error } = await client.auth.getSession();

      if (error) throw error;

      if (data.session?.user) {
        showApp(data.session.user);
      } else {
        showAuth();
      }

    } catch (error) {
      console.error('Erro ao verificar sessão:', error);

      showAuth();

      showMessage(
        authMessage,
        'Não foi possível verificar a sessão. Tente entrar novamente.',
        true
      );
    }
  }

  // Monitorar alterações de autenticação
  client.auth.onAuthStateChange((_event, session) => {
    if (session?.user) {
      showApp(session.user);
    } else {
      showAuth();
    }
  });

  // Inicialização
  restoreSession();

})();
