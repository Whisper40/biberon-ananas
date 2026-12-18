import 'dart:async';

import 'package:flutter/material.dart';

import '../services/pumping_guide.dart';

/// Affiche la dernière mesure du bruit ambiant et le volume d'alarme choisi.
/// Rien n'est affiché tant qu'aucune mesure n'existe (micro refusé…).
class AmbientNoiseLine extends StatefulWidget {
  const AmbientNoiseLine({required this.guide, this.style, super.key});

  final PumpingGuide guide;
  final TextStyle? style;

  @override
  State<AmbientNoiseLine> createState() => _AmbientNoiseLineState();
}

class _AmbientNoiseLineState extends State<AmbientNoiseLine> {
  Timer? _refresh;
  AmbientNoiseReading? _reading;

  @override
  void initState() {
    super.initState();
    _load();
    _refresh = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final reading = await widget.guide.ambientNoise();
    if (mounted && reading?.summary != _reading?.summary) {
      setState(() => _reading = reading);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reading = _reading;
    if (reading == null) return const SizedBox.shrink();
    return Text(
      reading.summary,
      textAlign: TextAlign.center,
      style: widget.style ?? Theme.of(context).textTheme.bodySmall,
    );
  }
}
