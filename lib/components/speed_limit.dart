import 'package:flutter/material.dart';

/// Ignore unavailable fixes without clearing an active warning.
double? averageSpeed(double first, double second) {
  if (!first.isFinite || !second.isFinite || first < 0 || second < 0) {
    return null;
  }
  return first / 2 + second / 2;
}

/// GPS reports meters per second. One mile is exactly 1609.344 meters.
double speedInUnit(double speed, String unit) {
  switch (unit) {
    case 'm/s':
      return speed;
    case 'km/h':
      return speed * 3.6;
    case 'miles/h':
      return speed / 0.44704;
    default:
      throw ArgumentError.value(unit, 'unit');
  }
}

double? parseLimit(String input, String unit) {
  final text = input.trim().replaceAll(',', '.');
  if (!RegExp(r'^(?:\d+|\d*\.\d+)$').hasMatch(text)) return null;
  final value = double.tryParse(text);
  if (value == null || !value.isFinite || value <= 0) return null;
  final double speed;
  switch (unit) {
    case 'm/s':
      speed = value;
      break;
    case 'km/h':
      speed = value / 3.6;
      break;
    case 'miles/h':
      speed = value * 0.44704;
      break;
    default:
      return null;
  }
  if (speed == 0 || !speedInUnit(speed, 'km/h').isFinite) return null;
  return speed;
}

class SpeedLimitBar extends StatefulWidget {
  const SpeedLimitBar({
    Key? key,
    required this.unit,
    required this.speeds,
  }) : super(key: key);

  final String unit;
  final Stream<double> speeds;

  @override
  State<SpeedLimitBar> createState() => _SpeedLimitBarState();
}

class _SpeedLimitBarState extends State<SpeedLimitBar> {
  double? _limit;

  Future<void> _edit() async {
    final unit = widget.unit;
    final form = GlobalKey<FormState>();
    double? proposed;
    void save(BuildContext context) {
      if (form.currentState!.validate()) {
        Navigator.pop(context, proposed);
      }
    }

    final result = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Speed limit'),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Speed limit ($unit)',
              errorMaxLines: 3,
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            validator: (text) {
              proposed = parseLimit(text ?? '', unit);
              return proposed == null ? 'Enter a number above zero' : null;
            },
            onFieldSubmitted: (_) => save(context),
          ),
        ),
        actions: [
          if (_limit != null)
            TextButton(
              onPressed: () => Navigator.pop(context, 0.0),
              child: const Text('Turn off'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => save(context),
            child: const Text('Set limit'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _limit = result == 0 ? null : result);
  }

  @override
  Widget build(BuildContext context) {
    final limit = _limit;
    final unit = widget.unit;
    var label = 'Off';
    if (limit != null) {
      final value = speedInUnit(limit, unit);
      final shown = double.parse(value.toStringAsPrecision(6));
      label = '$shown $unit';
    }
    return StreamBuilder<double>(
      stream: widget.speeds,
      builder: (context, snapshot) {
        // Keep one live region stable throughout each overspeed interval.
        final over = limit != null && (snapshot.data ?? 0) > limit;
        final title = over ? 'Speed limit exceeded' : 'Speed limit';
        return Material(
          color: over ? const Color(0xFF991B1B) : const Color(0xFF252222),
          child: InkWell(
            onTap: _edit,
            child: Semantics(
              button: true,
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      over ? Icons.warning : Icons.speed,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '$title: $label',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const Icon(Icons.edit, color: Colors.white),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
