import 'package:biberon_ananas/services/pumping_guide.dart';
import 'package:biberon_ananas/widgets/ambient_noise_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _GuideWithReading extends PumpingGuide {
  const _GuideWithReading(this.reading);

  final AmbientNoiseReading? reading;

  @override
  Future<AmbientNoiseReading?> ambientNoise() async => reading;
}

void main() {
  testWidgets('affiche le bruit mesuré et le volume choisi', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AmbientNoiseLine(
            guide: _GuideWithReading(
              AmbientNoiseReading(
                decibels: 52.4,
                label: 'normale',
                percent: 50,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.text('Ambiance normale (52 dB) · annonces à 50 %'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('n’affiche rien sans mesure', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AmbientNoiseLine(guide: _GuideWithReading(null))),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Ambiance'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
