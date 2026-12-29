import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// Converts [metersPerSecond] into [unit] ('m/s', 'km/h' or 'miles/h').
double speedFromMetersPerSecond(double metersPerSecond, String unit) {
  switch (unit) {
    case 'km/h':
      return metersPerSecond * 18 / 5;
    case 'miles/h':
      return metersPerSecond * 85 / 38;
    default:
      return metersPerSecond;
  }
}

/// Speed limit field, and an alert while the limit is exceeded.
///
/// The alert is raised once when the speed goes above the limit, and can be
/// raised again only after the speed has dropped below it.
class SpeedLimit extends StatefulWidget {
  const SpeedLimit({required this.speed, required this.unit, Key? key})
      : super(key: key);

  /// Current speed in m/s.
  final double speed;

  /// Unit shown to the user, in which the limit is typed.
  final String unit;

  @override
  _SpeedLimitState createState() => _SpeedLimitState();
}

class _SpeedLimitState extends State<SpeedLimit> {
  final TextEditingController _controller = TextEditingController();

  /// Limit as typed, kept with its unit so that switching units never drifts it.
  double? _limit;
  String _limitUnit = 'm/s';

  bool _isExceeded = false;
  bool _isInvalid = false;

  /// The limit in the shown unit, to at most two decimals like the gauge.
  String get _shownLimit {
    final double metersPerSecond =
        _limit! / speedFromMetersPerSecond(1, _limitUnit);
    return speedFromMetersPerSecond(metersPerSecond, widget.unit)
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'\.?0+$'), '');
  }

  String get _alertText => 'Speed limit exceeded: $_shownLimit ${widget.unit}';

  void _submit() {
    final String text = _controller.text.trim().replaceAll(',', '.');
    final double? value = double.tryParse(text);
    final bool isValid = value != null && value.isFinite && value > 0;
    setState(() {
      _limit = isValid ? value : null;
      _limitUnit = widget.unit;
      _isInvalid = text.isNotEmpty && !isValid;
      _isExceeded = false;
      _checkSpeed();
    });
  }

  void _checkSpeed() {
    if (_limit == null) return;
    // Compare what the user sees: the gauge rounds to two decimals.
    final double speed = double.parse(
      speedFromMetersPerSecond(widget.speed, _limitUnit).toStringAsFixed(2),
    );
    if (speed < _limit!) {
      _isExceeded = false;
    } else if (speed > _limit! && !_isExceeded) {
      _isExceeded = true;
      WidgetsBinding.instance!.addPostFrameCallback((_) {
        if (mounted && _isExceeded) {
          SemanticsService.announce(_alertText, Directionality.of(context));
        }
      });
    }
  }

  @override
  void didUpdateWidget(SpeedLimit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.unit != widget.unit && _limit != null) {
      _controller.text = _shownLimit;
    }
    _checkSpeed();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const Color accent = Color(0xFFE9A246);
    const TextStyle textStyle = TextStyle(color: Colors.white, fontSize: 18);

    return Padding(
      padding: const EdgeInsets.fromLTRB(25, 0, 25, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_isExceeded)
            Container(
              color: const Color(0xFFB00020),
              padding: const EdgeInsets.all(12),
              child: Text(
                _alertText,
                style: textStyle.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          const SizedBox(height: 10),
          // Merged so that screen readers read the label with the field.
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('Speed limit (${widget.unit})', style: textStyle),
                TextField(
                  controller: _controller,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  style: textStyle,
                  cursorColor: accent,
                  decoration: InputDecoration(
                    errorText: _isInvalid ? 'Enter a number above 0' : null,
                    errorMaxLines: 3,
                    enabledBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white54),
                    ),
                    focusedBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: accent),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // For numeric keyboards that have no done key.
          TextButton(
            onPressed: () {
              FocusScope.of(context).unfocus();
              _submit();
            },
            child: const Text(
              'Set speed limit',
              style: TextStyle(color: accent, fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}
