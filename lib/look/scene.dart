import 'package:flutter/widgets.dart';

import 'palette.dart';
import 'strings.dart';

/// What drifts through the air of a scene.
enum Weather { none, petals, rain, fireflies, stars }

/// A theme of the shelf: a backdrop that moves, the light it throws on the
/// books, and colours to go with it.
@immutable
class Scene {
  const Scene({
    required this.id,
    required this.name,
    required this.shader,
    required this.top,
    required this.bottom,
    required this.glow,
    required this.floor,
    required this.palette,
    this.weather = Weather.none,
    this.bookLight = const Color(0xFFFFFFFF),
    this.reflection = 0,
  });

  final String id;
  final Term name;
  final String shader;
  final Color top;
  final Color bottom;

  /// The colour of its light source.
  final Color glow;

  /// The shadow books cast.
  final Color floor;
  final Palette palette;
  final Weather weather;

  /// Multiplies the colours of the books.
  final Color bookLight;

  /// How clearly the floor mirrors the books.
  final double reflection;

  bool get dark => palette.dark;

  /// The colour the window opens with.
  Color get window => Color.lerp(top, bottom, 0.35)!;
}

const _white = Color(0xFFFFFFFF);

Palette _light(Color ink, Color ink2, Color ink3, Color sheet, Color accent) => Palette(
  dark: false,
  text: ink,
  text2: ink2,
  text3: ink3,
  line: ink.withValues(alpha: 0.10),
  fill: ink.withValues(alpha: 0.055),
  fill2: ink.withValues(alpha: 0.11),
  raised: _white,
  sheet: sheet,
  primary: ink,
  onPrimary: sheet,
  accent: accent,
  onAccent: _white,
  danger: const Color(0xFFC93A35),
);

Palette _dark(Color ink, Color ink2, Color ink3, Color sheet, Color accent, Color onAccent) =>
    Palette(
      dark: true,
      text: ink,
      text2: ink2,
      text3: ink3,
      line: ink.withValues(alpha: 0.10),
      fill: ink.withValues(alpha: 0.07),
      fill2: ink.withValues(alpha: 0.13),
      raised: Color.lerp(sheet, ink, 0.20)!,
      sheet: sheet,
      primary: ink,
      onPrimary: sheet,
      accent: accent,
      onAccent: onAccent,
      danger: const Color(0xFFFF7B72),
    );

final scenes = <Scene>[
  Scene(
    id: 'paper',
    name: Term.scenePaper,
    shader: 'paper',
    top: const Color(0xFFF8F4EB),
    bottom: const Color(0xFFE5DDCC),
    glow: const Color(0xFFFFF0CF),
    floor: const Color(0x4D5A4526),
    bookLight: const Color(0xFFFFFDF8),
    palette: _light(
      const Color(0xFF25221D),
      const Color(0xFF6B6356),
      const Color(0xFFA0978A),
      const Color(0xFFFBF8F1),
      const Color(0xFFD15B40),
    ),
  ),
  Scene(
    id: 'clouds',
    name: Term.sceneClouds,
    shader: 'clouds',
    top: const Color(0xFF9CC3E4),
    bottom: const Color(0xFFE9F1F5),
    glow: const Color(0xFFFFE9C4),
    floor: const Color(0x472C4A6A),
    reflection: 0.10,
    palette: _light(
      const Color(0xFF16283A),
      const Color(0xFF48617A),
      const Color(0xFF7F97AB),
      const Color(0xFFF5F9FC),
      const Color(0xFF2E78BE),
    ),
  ),
  Scene(
    id: 'petals',
    name: Term.scenePetals,
    shader: 'glow',
    top: const Color(0xFFFCEEF0),
    bottom: const Color(0xFFF0D3DB),
    glow: const Color(0xFFFFC9D6),
    floor: const Color(0x42804058),
    weather: Weather.petals,
    bookLight: const Color(0xFFFFF9F9),
    palette: _light(
      const Color(0xFF3C222A),
      const Color(0xFF7F5964),
      const Color(0xFFB2919B),
      const Color(0xFFFFF7F8),
      const Color(0xFFD6557A),
    ),
  ),
  Scene(
    id: 'hills',
    name: Term.sceneHills,
    shader: 'hills',
    top: const Color(0xFFF2F2EC),
    bottom: const Color(0xFFCFD8D1),
    glow: const Color(0xFFD9674A),
    floor: const Color(0x4D33473E),
    reflection: 0.08,
    bookLight: const Color(0xFFFAFCF8),
    palette: _light(
      const Color(0xFF1E2723),
      const Color(0xFF55635C),
      const Color(0xFF8D9A93),
      const Color(0xFFF7F8F4),
      const Color(0xFFBF4A31),
    ),
  ),
  Scene(
    id: 'stars',
    name: Term.sceneStars,
    shader: 'stars',
    top: const Color(0xFF080C22),
    bottom: const Color(0xFF1C1F47),
    glow: const Color(0xFF8FA6FF),
    floor: const Color(0xA6040614),
    weather: Weather.stars,
    bookLight: const Color(0xFFB9BEDD),
    reflection: 0.24,
    palette: _dark(
      const Color(0xFFEDF0FC),
      const Color(0xFFA9B1D2),
      const Color(0xFF6C76A0),
      const Color(0xFF171B3A),
      const Color(0xFFA8BAFF),
      const Color(0xFF10132C),
    ),
  ),
  Scene(
    id: 'rain',
    name: Term.sceneRain,
    shader: 'glow',
    top: const Color(0xFF1B262E),
    bottom: const Color(0xFF0D1418),
    glow: const Color(0xFFE7A862),
    floor: const Color(0xA6030607),
    weather: Weather.rain,
    bookLight: const Color(0xFFBCC5C9),
    reflection: 0.28,
    palette: _dark(
      const Color(0xFFE5ECEE),
      const Color(0xFFA0B0B7),
      const Color(0xFF66777F),
      const Color(0xFF1A242A),
      const Color(0xFFEBB06C),
      const Color(0xFF22180C),
    ),
  ),
  Scene(
    id: 'fireflies',
    name: Term.sceneFireflies,
    shader: 'glow',
    top: const Color(0xFF13241B),
    bottom: const Color(0xFF060E0A),
    glow: const Color(0xFF6FA86A),
    floor: const Color(0xA6020503),
    weather: Weather.fireflies,
    bookLight: const Color(0xFFBCCABB),
    reflection: 0.08,
    palette: _dark(
      const Color(0xFFE8F2E8),
      const Color(0xFFA2B7A6),
      const Color(0xFF647B6B),
      const Color(0xFF15251C),
      const Color(0xFFD9EC70),
      const Color(0xFF1A2208),
    ),
  ),
  Scene(
    id: 'aurora',
    name: Term.sceneAurora,
    shader: 'aurora',
    top: const Color(0xFF050912),
    bottom: const Color(0xFF0D1E27),
    glow: const Color(0xFF45E0B0),
    floor: const Color(0xA6010406),
    weather: Weather.stars,
    bookLight: const Color(0xFFB4C8C8),
    reflection: 0.26,
    palette: _dark(
      const Color(0xFFE7F5F2),
      const Color(0xFF9BB8B6),
      const Color(0xFF5D7A7C),
      const Color(0xFF101D25),
      const Color(0xFF74E8C6),
      const Color(0xFF052019),
    ),
  ),
];

Scene sceneById(String id, {required bool dark}) => scenes.firstWhere(
  (scene) => scene.id == id && scene.dark == dark,
  orElse: () => scenes.firstWhere((scene) => scene.dark == dark),
);
