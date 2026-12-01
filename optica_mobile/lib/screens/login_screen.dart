import 'package:flutter/material.dart';
import '../models/usuario.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../widgets/circle_decoration_painter.dart';

class LoginScreen extends StatefulWidget {
  /// Se llama con el Usuario ya logueado y con perfil cargado.
  /// Desde acá decidís a qué pantalla navegar según usuario.rol.
  final void Function(Usuario usuario) onLoginExitoso;

  const LoginScreen({super.key, required this.onLoginExitoso});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _authService = AuthService();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  bool _cargando = false;
  String _error = '';

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _onLogin() async {
    final email = _emailCtrl.text.trim();
    final password = _passCtrl.text.trim();

    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = '⚠  Completa todos los campos');
      return;
    }

    setState(() {
      _cargando = true;
      _error = '';
    });

    try {
      final usuario = await _authService.login(email, password);
      if (!mounted) return;
      widget.onLoginExitoso(usuario);
    } catch (e) {
      setState(() {
        _error = '⚠  ${e.toString().replaceFirst('Exception: ', '')}';
      });
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              _buildPanelSuperior(),
              _buildPanelInferior(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPanelSuperior() {
    return Container(
      height: 280,
      width: double.infinity,
      decoration: const BoxDecoration(gradient: AppColors.topPanelGradient),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: CircleDecorationPainter()),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.18),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withOpacity(0.35),
                      width: 1.5,
                    ),
                  ),
                  child: const Center(
                    child: Text(
                      '◎',
                      style: TextStyle(fontSize: 36, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'MiÓptica',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 3,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 2,
                  color: Colors.white.withOpacity(0.5),
                ),
                const SizedBox(height: 10),
                Text(
                  'Sistema de Inventarios',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.7),
                    fontSize: 12,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPanelInferior() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 32, 32, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Iniciar Sesión',
            style: TextStyle(
              color: AppColors.textDark,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 28),
          _campoLabel('CORREO ELECTRÓNICO'),
          const SizedBox(height: 6),
          _campoInput(
            controller: _emailCtrl,
            placeholder: 'correo@optica.com',
            obscure: false,
          ),
          const SizedBox(height: 20),
          _campoLabel('CONTRASEÑA'),
          const SizedBox(height: 6),
          _campoInput(
            controller: _passCtrl,
            placeholder: '••••••••••',
            obscure: true,
            onSubmit: (_) => _onLogin(),
          ),
          const SizedBox(height: 28),
          _botonEntrar(),
          const SizedBox(height: 12),
          SizedBox(
            height: 20,
            child: Text(
              _error,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.error, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _campoLabel(String texto) {
    return Text(
      texto,
      style: const TextStyle(
        color: AppColors.primary,
        fontSize: 10,
        fontWeight: FontWeight.bold,
        letterSpacing: 2,
      ),
    );
  }

  Widget _campoInput({
    required TextEditingController controller,
    required String placeholder,
    required bool obscure,
    void Function(String)? onSubmit,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      onSubmitted: onSubmit,
      style: const TextStyle(color: AppColors.textDark, fontSize: 14),
      decoration: InputDecoration(
        hintText: placeholder,
        hintStyle: const TextStyle(color: AppColors.textPlaceholder),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        enabledBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: AppColors.border, width: 1.5),
        ),
        focusedBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: AppColors.primary, width: 2),
        ),
      ),
    );
  }

  Widget _botonEntrar() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: _cargando ? null : AppColors.buttonGradient,
          color: _cargando ? const Color(0xFFF0C8A0) : null,
          borderRadius: BorderRadius.circular(10),
        ),
        child: ElevatedButton(
          onPressed: _cargando ? null : _onLogin,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: Text(
            _cargando ? 'Verificando...' : 'ENTRAR',
            style: TextStyle(
              color: _cargando ? const Color(0xFFC09070) : Colors.white,
              fontWeight: FontWeight.bold,
              letterSpacing: 3,
            ),
          ),
        ),
      ),
    );
  }
}