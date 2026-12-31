import 'package:flutter/material.dart';

import '../../core/theme/design_tokens.dart';

/// Indikator titik 6 digit + papan tombol numerik aman untuk PIN lokal.
class PinKeypad extends StatelessWidget {
  const PinKeypad({
    super.key,
    required this.pinLength,
    required this.currentLength,
    required this.onDigit,
    required this.onBackspace,
    this.enabled = true,
    this.leftAction,
  });

  final int pinLength;
  final int currentLength;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool enabled;
  final Widget? leftAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List<Widget>.generate(pinLength, (int index) {
            final bool filled = index < currentLength;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              margin: const EdgeInsets.symmetric(horizontal: 8),
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: filled
                    ? DesignTokens.brandGreen
                    : DesignTokens.pureWhite,
                border: Border.all(
                  color: filled
                      ? DesignTokens.brandGreen
                      : DesignTokens.borderSubtle,
                  width: 1.5,
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 24),
        _buildRow(<String>['1', '2', '3']),
        const SizedBox(height: 12),
        _buildRow(<String>['4', '5', '6']),
        const SizedBox(height: 12),
        _buildRow(<String>['7', '8', '9']),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 72,
              height: 60,
              child: leftAction ?? const SizedBox.shrink(),
            ),
            const SizedBox(width: 18),
            _digitButton('0'),
            const SizedBox(width: 18),
            SizedBox(
              width: 72,
              height: 60,
              child: InkWell(
                onTap: enabled ? onBackspace : null,
                borderRadius: BorderRadius.circular(30),
                child: const Icon(
                  Icons.backspace_outlined,
                  color: DesignTokens.textPrimary,
                  size: 24,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        _digitButton(digits[0]),
        const SizedBox(width: 18),
        _digitButton(digits[1]),
        const SizedBox(width: 18),
        _digitButton(digits[2]),
      ],
    );
  }

  Widget _digitButton(String digit) {
    return SizedBox(
      width: 72,
      height: 60,
      child: Material(
        color: enabled ? DesignTokens.pureWhite : DesignTokens.disabledBg,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          onTap: enabled ? () => onDigit(digit) : null,
          borderRadius: BorderRadius.circular(30),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: DesignTokens.borderSubtle),
            ),
            alignment: Alignment.center,
            child: Text(
              digit,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: enabled
                    ? DesignTokens.textPrimary
                    : DesignTokens.disabledText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
