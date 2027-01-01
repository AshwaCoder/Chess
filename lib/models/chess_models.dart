import 'package:flutter/material.dart';

enum GameMode { vsBot, passAndPlay, p2pHost, p2pClient }

enum PlayerSide { white, black, random }

class BoardTheme {
  final String id;
  final String name;
  final Color lightSquare;
  final Color darkSquare;
  final Color lastMoveLight;
  final Color lastMoveDark;
  final Color selectedSquare;
  final Color checkColor;

  const BoardTheme({
    required this.id,
    required this.name,
    required this.lightSquare,
    required this.darkSquare,
    required this.lastMoveLight,
    required this.lastMoveDark,
    required this.selectedSquare,
    this.checkColor = const Color(0xFFE03C31),
  });

  static const BoardTheme green = BoardTheme(
    id: 'green',
    name: 'Classic Green',
    lightSquare: Color(0xFFEEEED2),
    darkSquare: Color(0xFF769656),
    lastMoveLight: Color(0xFFF6F669),
    lastMoveDark: Color(0xFFBACA44),
    selectedSquare: Color(0xFFB3D35B),
  );

  static const BoardTheme brown = BoardTheme(
    id: 'brown',
    name: 'Tournament Wood',
    lightSquare: Color(0xFFF0D9B5),
    darkSquare: Color(0xFFB58863),
    lastMoveLight: Color(0xFFF7EC59),
    lastMoveDark: Color(0xFFD6C348),
    selectedSquare: Color(0xFFE8C95E),
  );

  static const BoardTheme blue = BoardTheme(
    id: 'blue',
    name: 'Ice Blue',
    lightSquare: Color(0xFFDEE3E6),
    darkSquare: Color(0xFF8CA2AD),
    lastMoveLight: Color(0xFFCDE2F5),
    lastMoveDark: Color(0xFF7EAAC9),
    selectedSquare: Color(0xFF73B0D8),
  );

  static const BoardTheme slate = BoardTheme(
    id: 'slate',
    name: 'Midnight Slate',
    lightSquare: Color(0xFFCACDD2),
    darkSquare: Color(0xFF6B7280),
    lastMoveLight: Color(0xFFE9E2A8),
    lastMoveDark: Color(0xFF9EA06B),
    selectedSquare: Color(0xFF9AB87A),
  );

  static const BoardTheme coral = BoardTheme(
    id: 'coral',
    name: 'Walnut Ember',
    lightSquare: Color(0xFFEBDFCF),
    darkSquare: Color(0xFF9E614A),
    lastMoveLight: Color(0xFFF5E38A),
    lastMoveDark: Color(0xFFC8A159),
    selectedSquare: Color(0xFFE6C56F),
  );

  static const List<BoardTheme> presets = [green, brown, blue, slate, coral];

  static BoardTheme byId(String id) {
    return presets.firstWhere((t) => t.id == id, orElse: () => green);
  }
}

class TimeControl {
  final String id;
  final String label;
  final String category;
  final int initialSeconds;
  final int incrementSeconds;

  const TimeControl({
    required this.id,
    required this.label,
    required this.category,
    required this.initialSeconds,
    required this.incrementSeconds,
  });

  bool get isUnlimited => initialSeconds == 0;

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'category': category,
    'initialSeconds': initialSeconds,
    'incrementSeconds': incrementSeconds,
  };

  factory TimeControl.fromJson(Map<String, dynamic> json) => TimeControl(
    id: json['id'] as String? ?? '10+0',
    label: json['label'] as String? ?? '10 min',
    category: json['category'] as String? ?? 'Rapid',
    initialSeconds: (json['initialSeconds'] as num?)?.toInt() ?? 600,
    incrementSeconds: (json['incrementSeconds'] as num?)?.toInt() ?? 0,
  );

  static const List<TimeControl> presets = [
    TimeControl(
      id: '1+0',
      label: '1 min',
      category: 'Bullet',
      initialSeconds: 60,
      incrementSeconds: 0,
    ),
    TimeControl(
      id: '2+1',
      label: '2 | 1',
      category: 'Bullet',
      initialSeconds: 120,
      incrementSeconds: 1,
    ),
    TimeControl(
      id: '3+0',
      label: '3 min',
      category: 'Blitz',
      initialSeconds: 180,
      incrementSeconds: 0,
    ),
    TimeControl(
      id: '3+2',
      label: '3 | 2',
      category: 'Blitz',
      initialSeconds: 180,
      incrementSeconds: 2,
    ),
    TimeControl(
      id: '5+0',
      label: '5 min',
      category: 'Blitz',
      initialSeconds: 300,
      incrementSeconds: 0,
    ),
    TimeControl(
      id: '10+0',
      label: '10 min',
      category: 'Rapid',
      initialSeconds: 600,
      incrementSeconds: 0,
    ),
    TimeControl(
      id: '15+10',
      label: '15 | 10',
      category: 'Rapid',
      initialSeconds: 900,
      incrementSeconds: 10,
    ),
    TimeControl(
      id: '30+0',
      label: '30 min',
      category: 'Classical',
      initialSeconds: 1800,
      incrementSeconds: 0,
    ),
    TimeControl(
      id: 'unlimited',
      label: 'No Clock',
      category: 'Casual',
      initialSeconds: 0,
      incrementSeconds: 0,
    ),
  ];

  static TimeControl byId(String id) {
    return presets.firstWhere((t) => t.id == id, orElse: () => presets[5]);
  }
}

enum BotStyle { balanced, beginner, aggressive, solid, tactical }

class BotProfile {
  final String id;
  final String name;
  final int rating;
  final String tagline;
  final int depth;
  final int maxThinkMs;
  final double blunderChance;
  final int topMovePool;
  final int maxPoolLossCp;
  final int evalNoiseCp;
  final double temperature;
  final BotStyle style;
  final bool useOpeningBook;
  final bool useQuiescence;
  final Color accentColor;
  final IconData icon;

  const BotProfile({
    required this.id,
    required this.name,
    required this.rating,
    required this.tagline,
    required this.depth,
    required this.maxThinkMs,
    required this.blunderChance,
    required this.topMovePool,
    required this.maxPoolLossCp,
    required this.evalNoiseCp,
    required this.temperature,
    required this.style,
    required this.useOpeningBook,
    required this.useQuiescence,
    required this.accentColor,
    required this.icon,
  });

  static const List<BotProfile> presets = [
    BotProfile(
      id: 'martin',
      name: 'Aarav',
      rating: 400,
      tagline: 'Casual & unpredictable beginner',
      depth: 1,
      maxThinkMs: 250,
      blunderChance: 0.34,
      topMovePool: 8,
      maxPoolLossCp: 280,
      evalNoiseCp: 70,
      temperature: 140,
      style: BotStyle.beginner,
      useOpeningBook: true,
      useQuiescence: false,
      accentColor: Color(0xFF6B9E78),
      icon: Icons.sentiment_very_satisfied,
    ),
    BotProfile(
      id: 'elani',
      name: 'Maya',
      rating: 800,
      tagline: 'Spots captures, plays fun sidelines',
      depth: 2,
      maxThinkMs: 380,
      blunderChance: 0.16,
      topMovePool: 6,
      maxPoolLossCp: 165,
      evalNoiseCp: 42,
      temperature: 85,
      style: BotStyle.balanced,
      useOpeningBook: true,
      useQuiescence: false,
      accentColor: Color(0xFF4A90A4),
      icon: Icons.school,
    ),
    BotProfile(
      id: 'nelson',
      name: 'Kabir',
      rating: 1150,
      tagline: 'Aggressive attacker · Loves gambits & checks',
      depth: 2,
      maxThinkMs: 600,
      blunderChance: 0.06,
      topMovePool: 5,
      maxPoolLossCp: 95,
      evalNoiseCp: 24,
      temperature: 52,
      style: BotStyle.aggressive,
      useOpeningBook: true,
      useQuiescence: true,
      accentColor: Color(0xFFD9822B),
      icon: Icons.local_fire_department,
    ),
    BotProfile(
      id: 'david',
      name: 'Rohan',
      rating: 1450,
      tagline: 'Solid positional club player',
      depth: 3,
      maxThinkMs: 950,
      blunderChance: 0.02,
      topMovePool: 4,
      maxPoolLossCp: 58,
      evalNoiseCp: 14,
      temperature: 32,
      style: BotStyle.solid,
      useOpeningBook: true,
      useQuiescence: true,
      accentColor: Color(0xFF7B68EE),
      icon: Icons.psychology,
    ),
    BotProfile(
      id: 'sofia',
      name: 'Ananya',
      rating: 1750,
      tagline: 'Sharp tactician with rich opening prep',
      depth: 4,
      maxThinkMs: 1450,
      blunderChance: 0.0,
      topMovePool: 4,
      maxPoolLossCp: 38,
      evalNoiseCp: 9,
      temperature: 22,
      style: BotStyle.tactical,
      useOpeningBook: true,
      useQuiescence: true,
      accentColor: Color(0xFFCF5C60),
      icon: Icons.bolt,
    ),
    BotProfile(
      id: 'master',
      name: 'Vikram',
      rating: 2050,
      tagline: 'Deep search, varied master repertoire',
      depth: 5,
      maxThinkMs: 2200,
      blunderChance: 0.0,
      topMovePool: 3,
      maxPoolLossCp: 24,
      evalNoiseCp: 6,
      temperature: 15,
      style: BotStyle.balanced,
      useOpeningBook: true,
      useQuiescence: true,
      accentColor: Color(0xFFE5B84B),
      icon: Icons.workspace_premium,
    ),
  ];

  static BotProfile byId(String id) {
    return presets.firstWhere((b) => b.id == id, orElse: () => presets[2]);
  }
}

class AppSettings {
  final String playerName;
  final String themeId;
  final bool soundEnabled;
  final bool hapticsEnabled;
  final bool showLegalMoves;
  final bool showCoordinates;
  final bool showEvalBar;
  final bool autoFlipPassAndPlay;

  const AppSettings({
    this.playerName = 'Player',
    this.themeId = 'green',
    this.soundEnabled = true,
    this.hapticsEnabled = true,
    this.showLegalMoves = true,
    this.showCoordinates = true,
    this.showEvalBar = true,
    this.autoFlipPassAndPlay = false,
  });

  BoardTheme get boardTheme => BoardTheme.byId(themeId);

  AppSettings copyWith({
    String? playerName,
    String? themeId,
    bool? soundEnabled,
    bool? hapticsEnabled,
    bool? showLegalMoves,
    bool? showCoordinates,
    bool? showEvalBar,
    bool? autoFlipPassAndPlay,
  }) {
    return AppSettings(
      playerName: playerName ?? this.playerName,
      themeId: themeId ?? this.themeId,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      showLegalMoves: showLegalMoves ?? this.showLegalMoves,
      showCoordinates: showCoordinates ?? this.showCoordinates,
      showEvalBar: showEvalBar ?? this.showEvalBar,
      autoFlipPassAndPlay: autoFlipPassAndPlay ?? this.autoFlipPassAndPlay,
    );
  }

  Map<String, dynamic> toJson() => {
    'playerName': playerName,
    'themeId': themeId,
    'soundEnabled': soundEnabled,
    'hapticsEnabled': hapticsEnabled,
    'showLegalMoves': showLegalMoves,
    'showCoordinates': showCoordinates,
    'showEvalBar': showEvalBar,
    'autoFlipPassAndPlay': autoFlipPassAndPlay,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    playerName: json['playerName'] as String? ?? 'Player',
    themeId: json['themeId'] as String? ?? 'green',
    soundEnabled: json['soundEnabled'] as bool? ?? true,
    hapticsEnabled: json['hapticsEnabled'] as bool? ?? true,
    showLegalMoves: json['showLegalMoves'] as bool? ?? true,
    showCoordinates: json['showCoordinates'] as bool? ?? true,
    showEvalBar: json['showEvalBar'] as bool? ?? true,
    autoFlipPassAndPlay: json['autoFlipPassAndPlay'] as bool? ?? false,
  );
}

class GameRecord {
  final String id;
  final String whiteName;
  final String blackName;
  final String modeLabel;
  final String result; // "1-0", "0-1", "1/2-1/2"
  final String reason;
  final String timeControlLabel;
  final String pgn;
  final int moveCount;
  final DateTime playedAt;

  const GameRecord({
    required this.id,
    required this.whiteName,
    required this.blackName,
    required this.modeLabel,
    required this.result,
    required this.reason,
    required this.timeControlLabel,
    required this.pgn,
    required this.moveCount,
    required this.playedAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'whiteName': whiteName,
    'blackName': blackName,
    'modeLabel': modeLabel,
    'result': result,
    'reason': reason,
    'timeControlLabel': timeControlLabel,
    'pgn': pgn,
    'moveCount': moveCount,
    'playedAt': playedAt.toIso8601String(),
  };

  factory GameRecord.fromJson(Map<String, dynamic> json) => GameRecord(
    id: json['id'] as String? ?? '',
    whiteName: json['whiteName'] as String? ?? 'White',
    blackName: json['blackName'] as String? ?? 'Black',
    modeLabel: json['modeLabel'] as String? ?? 'Game',
    result: json['result'] as String? ?? '1/2-1/2',
    reason: json['reason'] as String? ?? '',
    timeControlLabel: json['timeControlLabel'] as String? ?? '10 min',
    pgn: json['pgn'] as String? ?? '',
    moveCount: (json['moveCount'] as num?)?.toInt() ?? 0,
    playedAt:
        DateTime.tryParse(json['playedAt'] as String? ?? '') ?? DateTime.now(),
  );
}
