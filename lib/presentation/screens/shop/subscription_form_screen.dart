import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:uuid/uuid.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/domain/providers/string_translator_provider.dart';
import 'package:jugendkompass_app/domain/providers/supabase_provider.dart';
import 'package:jugendkompass_app/presentation/screens/shop/order_success_screen.dart';

class SubscriptionFormScreen extends ConsumerStatefulWidget {
  const SubscriptionFormScreen({super.key});

  @override
  ConsumerState<SubscriptionFormScreen> createState() =>
      _SubscriptionFormScreenState();
}

class _SubscriptionFormScreenState
    extends ConsumerState<SubscriptionFormScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _streetCtrl = TextEditingController();
  final _postalCodeCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _countryCtrl = TextEditingController(text: AppTranslations.t('country_germany'));
  final _addressExtraCtrl = TextEditingController();

  String _shippingMethod = 'standard'; // 'standard' | 'pickup'
  bool _isSubmitting = false;

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _streetCtrl.dispose();
    _postalCodeCtrl.dispose();
    _cityCtrl.dispose();
    _countryCtrl.dispose();
    _addressExtraCtrl.dispose();
    super.dispose();
  }

  String? _required(String? value, String fieldName) {
    if (value == null || value.trim().isEmpty) {
      return context.tr('field_required', {'field': fieldName});
    }
    return null;
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) return context.tr('field_required', {'field': context.tr('email_field')});
    final emailRegex = RegExp(r'^[\w.+-]+@([\w-]+\.)+[a-zA-Z]{2,}$');
    if (!emailRegex.hasMatch(value.trim())) return context.tr('email_invalid');
    return null;
  }

  final _orderId = const Uuid().v4();

  /// Replaces the form in the stack.
  void _showSuccess() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => OrderSuccessScreen(pickup: _shippingMethod == 'pickup')),
    );
  }

  Future<void> _submit() async {
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      Scrollable.ensureVisible(invalid.first.context,
          alignment: 0.2, duration: const Duration(milliseconds: 300));
      return;
    }
    setState(() => _isSubmitting = true);

    try {
      final supabase = ref.read(supabaseProvider);

      await supabase.from('subscriptions').insert({
        // Same id on a retry: no second order when only the answer got lost.
        'id': _orderId,
        'first_name': _firstNameCtrl.text.trim(),
        'last_name': _lastNameCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
        'street': _streetCtrl.text.trim(),
        'postal_code': _postalCodeCtrl.text.trim(),
        'city': _cityCtrl.text.trim(),
        'country': _countryCtrl.text.trim(),
        'address_extra': _addressExtraCtrl.text.trim().isEmpty
            ? null
            : _addressExtraCtrl.text.trim(),
        'shipping_method': _shippingMethod,
      });

      if (mounted) {
        _showSuccess();
      }
    } catch (e) {
      if (e is PostgrestException && e.code == '23505') {
        if (mounted) _showSuccess();
        return;
      }
      if (mounted) {
        SnackBarUtils.showError(
          context,
          context.tr('submit_error'),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final translate = ref.watch(stringTranslatorProvider);

    final inputDecoration = InputDecoration(
      filled: true,
      fillColor: DesignTokens.getGlassBackground(brightness, 0.18),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
        borderSide: BorderSide(
          color: brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
        borderSide: BorderSide(
          color: brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
        borderSide: BorderSide(color: DesignTokens.primaryRed, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
        borderSide: const BorderSide(color: Colors.redAccent, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );

    Widget sectionTitle(String text) => Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 8),
          child: Text(
            text,
            style: AppFonts.uiStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: DesignTokens.primaryRed,
              letterSpacing: 0.8,
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(translate('Heft bestellen')),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Form(
        key: _formKey,
        // Not a ListView: that one drops fields that are scrolled away, and
        // dropped fields are not checked.
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            left: DesignTokens.paddingHorizontal,
            right: DesignTokens.paddingHorizontal,
            top: 8,
            bottom: DesignTokens.overlayPaddingBase + 24,
          ),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Intro ────────────────────────────────────────────────
            const SizedBox(height: 8),
            Text(
              translate('Das Heft bequem zu dir nach Hause bestellen'),
              style: AppFonts.uiStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),

            // ── Persönliche Daten ───────────────────────────────────────
            sectionTitle(context.tr('personal_data_section')),

            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _firstNameCtrl,
                    decoration: inputDecoration.copyWith(labelText: '${context.tr('first_name')} *'),
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => _required(v, context.tr('first_name')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _lastNameCtrl,
                    decoration: inputDecoration.copyWith(labelText: '${context.tr('last_name')} *'),
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => _required(v, context.tr('last_name')),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            TextFormField(
              controller: _emailCtrl,
              decoration: inputDecoration.copyWith(
                labelText: '${context.tr('email_field')} *',
                prefixIcon: const Icon(Icons.email_outlined),
              ),
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              validator: _validateEmail,
            ),

            const SizedBox(height: 12),

            TextFormField(
              controller: _phoneCtrl,
              decoration: inputDecoration.copyWith(
                labelText: context.tr('phone_optional'),
                prefixIcon: const Icon(Icons.phone_outlined),
              ),
              keyboardType: TextInputType.phone,
            ),

            // ── Lieferadresse ────────────────────────────────────────
            sectionTitle(context.tr('delivery_address_section')),

            TextFormField(
              controller: _streetCtrl,
              decoration: inputDecoration.copyWith(
                labelText: '${context.tr('street_and_number')} *',
                prefixIcon: const Icon(Icons.location_on_outlined),
              ),
              validator: (v) => _required(v, context.tr('street_and_number')),
            ),

            const SizedBox(height: 12),

            TextFormField(
              controller: _addressExtraCtrl,
              decoration: inputDecoration.copyWith(
                labelText: context.tr('address_extra_optional'),
              ),
            ),

            const SizedBox(height: 12),

            Row(
              children: [
                SizedBox(
                  width: 120,
                  child: TextFormField(
                    controller: _postalCodeCtrl,
                    decoration: inputDecoration.copyWith(labelText: '${context.tr('postal_code')} *'),
                    // Other countries have letters or a dash (00-950).
                    keyboardType: AppTranslations.currentLanguage == AppLanguage.de
                        ? TextInputType.number
                        : TextInputType.text,
                    validator: (v) => _required(v, context.tr('postal_code')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _cityCtrl,
                    decoration: inputDecoration.copyWith(labelText: '${context.tr('city')} *'),
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => _required(v, context.tr('city')),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            TextFormField(
              controller: _countryCtrl,
              decoration: inputDecoration.copyWith(
                labelText: '${context.tr('country')} *',
                prefixIcon: const Icon(Icons.flag_outlined),
              ),
              textCapitalization: TextCapitalization.words,
              validator: (v) => _required(v, context.tr('country')),
            ),

            // ── Versandart ───────────────────────────────────────────
            sectionTitle(context.tr('shipping_method_section')),

            _ShippingMethodSelector(
              selected: _shippingMethod,
              onChanged: (val) => setState(() => _shippingMethod = val),
              brightness: brightness,
            ),

            const SizedBox(height: 32),

            // ── Submit Button ────────────────────────────────────────
            SizedBox(
              height: 56,
              child: FilledButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: DesignTokens.primaryRed,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      DesignTokens.primaryRed.withValues(alpha: 0.4),
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(DesignTokens.radiusButtons),
                  ),
                ),
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text(
                  _isSubmitting ? context.tr('sending') : context.tr('place_order'),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            Text(
              context.tr('required_fields_note'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: DesignTokens.getTextSecondary(brightness),
              ),
              textAlign: TextAlign.center,
            ),
          ],
          ),
        ),
      ),
    );
  }
}

// ── Versandart-Selector ──────────────────────────────────────────────────────

class _ShippingMethodSelector extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;
  final Brightness brightness;

  const _ShippingMethodSelector({
    required this.selected,
    required this.onChanged,
    required this.brightness,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _ShippingOption(
          value: 'standard',
          selected: selected,
          icon: Icons.local_shipping_outlined,
          title: context.tr('standard_shipping'),
          subtitle: context.tr('standard_shipping_desc'),
          onChanged: onChanged,
          brightness: brightness,
        ),
        const SizedBox(height: 10),
        _ShippingOption(
          value: 'pickup',
          selected: selected,
          icon: Icons.store_outlined,
          title: context.tr('pickup'),
          subtitle: context.tr('pickup_desc'),
          onChanged: onChanged,
          brightness: brightness,
        ),
      ],
    );
  }
}

class _ShippingOption extends StatelessWidget {
  final String value;
  final String selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final ValueChanged<String> onChanged;
  final Brightness brightness;

  const _ShippingOption({
    required this.value,
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onChanged,
    required this.brightness,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = value == selected;
    return GestureDetector(
      onTap: () => onChanged(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? DesignTokens.primaryRed.withValues(alpha: 0.08)
              : DesignTokens.getGlassBackground(brightness, 0.18),
          borderRadius:
              BorderRadius.circular(DesignTokens.radiusMiddleContainers),
          border: Border.all(
            color: isSelected
                ? DesignTokens.primaryRed
                : (brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.12)
                    : Colors.black.withValues(alpha: 0.08)),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color:
                  isSelected ? DesignTokens.primaryRed : Colors.grey,
              size: 24,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: isSelected ? DesignTokens.primaryRed : null,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: DesignTokens.getTextSecondary(brightness),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
              color: isSelected
                  ? DesignTokens.primaryRed
                  : DesignTokens.getTextSecondary(brightness),
            ),
          ],
        ),
      ),
    );
  }
}
