import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' show ClientException;

import '../../../core/gemini/api_key_storage.dart';
import '../../../core/gemini/gemini_service.dart';
import '../../../core/theme/app_theme.dart';
import '../logic/shopping_list_logic.dart';
import '../logic/shopping_wish.dart';
import '../models/meal_plan.dart';

class MissingApiKeyException implements Exception {
  const MissingApiKeyException();
}

/// Sends one wish to Gemini (overridable in tests).
final shoppingWishServiceProvider =
    Provider<Future<Map<String, dynamic>> Function(String input)>(
      (ref) => (input) async {
        final apiKey = await loadApiKey();
        if (apiKey == null || apiKey.isEmpty) {
          throw const MissingApiKeyException();
        }
        final (answer, _) = await callGeminiJson(
          systemPrompt: shoppingWishPrompt,
          responseSchema: shoppingWishSchema,
          model: productionModel,
          apiKey: apiKey,
          userNote: input,
        );
        return answer;
      },
    );

/// "Como quer a semana?": turns one sentence into a draft configuration.
/// Nothing is saved here; the person reviews the sheet and generates the list.
class ShoppingWishField extends ConsumerStatefulWidget {
  const ShoppingWishField({
    super.key,
    required this.plan,
    required this.config,
    required this.onChanged,
  });

  final PlanDoc plan;
  final ShoppingConfig config;
  final ValueChanged<ShoppingConfig> onChanged;

  @override
  ConsumerState<ShoppingWishField> createState() => _ShoppingWishFieldState();
}

class _ShoppingWishFieldState extends ConsumerState<ShoppingWishField> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _message;
  bool _failed = false;

  /// Config before the last applied wish, and the one it produced.
  (ShoppingConfig, ShoppingConfig)? _undo;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final wish = _ctrl.text.trim();
    if (wish.isEmpty || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
      _undo = null;
    });

    var failed = false;
    String message;
    try {
      final answer = await ref.read(shoppingWishServiceProvider)(
        buildShoppingWishInput(
          plan: widget.plan,
          config: widget.config,
          wish: wish,
        ),
      );
      if (!mounted) return;
      // Edits made while waiting are kept: apply over the current config.
      final before = widget.config;
      final result = applyShoppingWish(
        plan: widget.plan,
        config: before,
        answer: answer,
      );
      if (result.changes == 0) {
        message = 'Nada mudou. Cite alimentos que estão no seu plano.';
      } else {
        _undo = (before, result.config);
        widget.onChanged(result.config);
        message = result.changes == 1
            ? '1 escolha ajustada. Confira abaixo.'
            : '${result.changes} escolhas ajustadas. Confira abaixo.';
      }
    } catch (e) {
      failed = true;
      message = switch (e) {
        MissingApiKeyException() =>
          'Adicione sua chave do Gemini em Configurações.',
        SocketException() ||
        ClientException() ||
        TimeoutException() => 'Sem conexão. Ajuste as refeições abaixo.',
        GeminiRateLimitException() =>
          'Muitos pedidos agora. Tente de novo em um minuto.',
        _ => 'Não deu certo. Tente de novo ou ajuste abaixo.',
      };
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = failed;
      _message = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final undo = _undo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _ctrl,
          enabled: !_busy,
          minLines: 1,
          maxLines: 3,
          maxLength: maxShoppingWishLength,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _send(),
          decoration: InputDecoration(
            labelText: 'Como quer a semana?',
            hintText: 'Sem peixe, mais batata doce',
            counterText: '',
            suffixIcon: _busy
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : IconButton(
                    tooltip: 'Ajustar com Gemini',
                    onPressed: _send,
                    icon: Icon(Icons.auto_awesome, color: scheme.primary),
                  ),
          ),
        ),
        if (_message != null)
          Row(
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      _message!,
                      style: GemaTextStyles.body.copyWith(
                        color: _failed ? scheme.error : textSub,
                      ),
                    ),
                  ),
                ),
              ),
              // Offered until the person edits something else by hand.
              if (undo != null && identical(undo.$2, widget.config))
                TextButton(
                  onPressed: () {
                    widget.onChanged(undo.$1);
                    setState(() {
                      _undo = null;
                      _message = null;
                    });
                  },
                  child: const Text('Desfazer'),
                ),
            ],
          ),
      ],
    );
  }
}
