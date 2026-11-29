import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../core/app_text.dart';
import '../../core/navigation.dart';
import '../../models/app_contact.dart';
import '../../services/account_prefs_service.dart';
import '../../widgets/app_message.dart';
import '../../widgets/circle_icon_button.dart';
import '../settings/autocompletado_beta_screen.dart';
import 'send_receipt_screen.dart';
import 'widgets/sending_overlay.dart';

/// Pantalla "Yapear a" -> Selección de otra entidad financiera + modal de confirmación.
class OtherBanksScreen extends StatefulWidget {
  final String phone;
  final double amount;
  final String message;
  final List<String> initialEntities;
  final String? cachedBankName;
  final String? cachedHolderName;

  const OtherBanksScreen({
    super.key,
    required this.phone,
    required this.amount,
    required this.message,
    this.initialEntities = const [],
    this.cachedBankName,
    this.cachedHolderName,
  });

  @override
  State<OtherBanksScreen> createState() => _OtherBanksScreenState();
}

class _OtherBanksScreenState extends State<OtherBanksScreen> {
  static const _purple = Color(0xFF742384);
  static const _purpleSoft = Color(0xFFF5EAF8);
  static const _teal = Color(0xFF0AC5B3);
  static const _textDark = Color(0xFF2A2540);
  static const _textGrey = Color(0xFF5E5A70);
  static const _cardSoft = Color(0xFFF4F3F8);
  static const _infoBg = Color(0xFFE1F0FF);
  static const _infoBlue = Color(0xFF1E88E5);

  List<String> _entidades = [];
  bool _cargandoLista = false;
  String? _entidadConsultando;

  String get _numeroLimpio => widget.phone.replaceAll(RegExp(r'\D'), '');

  String get _numeroFormateado {
    final d = _numeroLimpio;
    if (d.length == 9) {
      return '${d.substring(0, 3)} ${d.substring(3, 6)} ${d.substring(6)}';
    }
    return widget.phone;
  }

  @override
  void initState() {
    super.initState();
    _entidades = List<String>.from(widget.initialEntities);
    if (_entidades.isEmpty) {
      _cargarEntidades();
    }
  }

  Future<Map<String, dynamic>?> _llamarBuscarContacto({
    required String numero,
    String? bancoForzado,
  }) async {
    try {
      final ctrl = AutocompletadoController.instance;
      final res = await http
          .post(
            Uri.parse('${ctrl.baseUrl}/buscar-contacto'),
            headers: ctrl.jsonHeaders,
            body: jsonEncode({
              'numero': numero.trim(),
              'bancoForzado': bancoForzado,
            }),
          )
          .timeout(const Duration(seconds: 60));

      if (res.statusCode == 200) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _cargarEntidades() async {
    if (_numeroLimpio.length != 9) return;
    setState(() => _cargandoLista = true);

    final data = await _llamarBuscarContacto(
      numero: _numeroLimpio,
      bancoForzado: null,
    );
    if (!mounted) return;

    final rawEnt = data?['entidades'];
    final bancoCache = data?['banco']?.toString().trim() ?? '';

    setState(() {
      _cargandoLista = false;
      if (rawEnt is List && rawEnt.isNotEmpty) {
        _entidades = rawEnt.map((e) => e.toString()).toList();
      } else if (data?['success'] == true &&
          bancoCache.isNotEmpty &&
          bancoCache.toLowerCase() != 'yape') {
        _entidades = [bancoCache];
      }
    });
  }

  void _closeFlow() {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _onTapEntidad(String entidad) async {
    if (_entidadConsultando != null) return;

    // Si ya tenemos el titular en memoria desde SendAmountScreen, abre al instante (0 ms)
    if (widget.cachedHolderName != null &&
        widget.cachedHolderName!.isNotEmpty &&
        widget.cachedBankName != null &&
        widget.cachedBankName!.toLowerCase() == entidad.toLowerCase()) {
      _mostrarModalConfirmacion(
        titular: widget.cachedHolderName!,
        entidad: entidad,
      );
      return;
    }

    setState(() => _entidadConsultando = entidad);

    final data = await _llamarBuscarContacto(
      numero: _numeroLimpio,
      bancoForzado: entidad,
    );

    if (!mounted) return;
    setState(() => _entidadConsultando = null);

    final nombreRaw = data?['nombre']?.toString().trim() ?? '';
    final titular = (data?['success'] == true &&
            nombreRaw.isNotEmpty &&
            nombreRaw.toLowerCase() != 'no leído')
        ? nombreRaw
        : _numeroFormateado;

    _mostrarModalConfirmacion(
      titular: titular,
      entidad: entidad,
    );
  }

  Future<void> _confirmarYapeo({
    required String titular,
    required String entidad,
  }) async {
    final navigator = Navigator.of(context);
    final when = DateTime.now();

    showSendingOverlay(context);
    final currentBalance = AccountPrefsService.instance.balance;
    await AccountPrefsService.instance
        .setBalance(currentBalance - widget.amount);
    await Future.delayed(const Duration(milliseconds: 1500));
    if (!mounted) return;

    navigator.pushAndRemoveUntil(
      slideRoute(
        SendReceiptScreen(
          contact: AppContact(titular, widget.phone),
          amount: widget.amount,
          message: widget.message,
          dateTime: when,
          destination: entidad,
        ),
      ),
      (route) => route.isFirst,
    );
  }

  void _mostrarModalConfirmacion({
    required String titular,
    required String entidad,
  }) {
    final montoFormateado = 'S/ ${widget.amount.toStringAsFixed(2)}';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    color: _purpleSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.swap_horiz_rounded,
                    color: _purple,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Vas a yapear a:',
                  style: appFont(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: _purple,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  titular,
                  textAlign: TextAlign.center,
                  style: appFont(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: _purple,
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: _infoBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: _infoBlue,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          'i',
                          style: appFont(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            height: 1.0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Este tipo de yapeo puede necesitar más tiempo para llegar a la entidad destino.',
                          style: appFont(
                            fontSize: 13.5,
                            color: _textDark,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: _cardSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Monto:',
                            style: appFont(
                              fontSize: 15.5,
                              color: _textDark,
                            ),
                          ),
                          Text(
                            montoFormateado,
                            style: appFont(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _textDark,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Destino:',
                            style: appFont(
                              fontSize: 15.5,
                              color: _textDark,
                            ),
                          ),
                          Text(
                            entidad,
                            style: appFont(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _textDark,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _confirmarYapeo(titular: titular, entidad: entidad);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _teal,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Confirmar yapeo',
                      style: appFont(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    'Cancelar',
                    style: appFont(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: _teal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Row(
                  children: [
                    CircleIconButton(
                      icon: Icons.arrow_back_rounded,
                      heroTag: navBackHeroTag,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const Spacer(),
                    CircleIconButton(
                      icon: Icons.close_rounded,
                      heroTag: 'nav_close_hero',
                      onTap: _closeFlow,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Yapear a',
                        style: appFont(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: _purple,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: _cardSoft,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Número nuevo',
                                    style: appFont(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w500,
                                      color: _textDark,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _numeroFormateado,
                                    style: appFont(
                                      fontSize: 14.5,
                                      color: _textGrey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: () => showAppMessage(
                                context,
                                'Invitación enviada.',
                                error: false,
                              ),
                              child: Text(
                                'Invitar a Yape',
                                style: appFont(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w500,
                                  color: _teal,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 26),
                      Text(
                        'Selecciona otra entidad financiera',
                        style: appFont(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: _textDark,
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (_cargandoLista)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: CircularProgressIndicator(color: _purple),
                          ),
                        )
                      else if (_entidades.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: _cardSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'No se encontraron otras entidades financieras para este número.',
                            style: appFont(fontSize: 14.5, color: _textGrey),
                          ),
                        )
                      else
                        ..._entidades.map((entidad) {
                          final cargandoEsta = _entidadConsultando == entidad;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: GestureDetector(
                              onTap: () => _onTapEntidad(entidad),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 16,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.08),
                                      blurRadius: 12,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: const BoxDecoration(
                                        color: _purpleSoft,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.swap_horiz_rounded,
                                        color: _purple,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Text(
                                        entidad,
                                        style: appFont(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w500,
                                          color: _textDark,
                                        ),
                                      ),
                                    ),
                                    if (cargandoEsta)
                                      const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: _purple,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}