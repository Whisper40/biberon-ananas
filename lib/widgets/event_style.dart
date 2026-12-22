import 'package:flutter/material.dart';

import '../models/baby_event.dart';

/// Icône et couleur de fond de chaque type d'événement.
({IconData icon, Color tint}) eventStyle(BabyEventType type) => switch (type) {
  BabyEventType.breastfeeding => (
    icon: Icons.child_care_rounded,
    tint: const Color(0xFFFCE3E2),
  ),
  BabyEventType.bottle => (
    icon: Icons.local_drink_rounded,
    tint: const Color(0xFFE2F0FF),
  ),
  BabyEventType.pumping => (
    icon: Icons.water_drop_rounded,
    tint: const Color(0xFFE8E2FF),
  ),
  BabyEventType.diaper => (
    icon: Icons.baby_changing_station_rounded,
    tint: const Color(0xFFFFF4C7),
  ),
  BabyEventType.meal => (
    icon: Icons.restaurant_rounded,
    tint: const Color(0xFFE6F4D7),
  ),
  BabyEventType.weight => (
    icon: Icons.monitor_weight_rounded,
    tint: const Color(0xFFFFEBCD),
  ),
  BabyEventType.height => (
    icon: Icons.height_rounded,
    tint: const Color(0xFFE1F2E8),
  ),
};
