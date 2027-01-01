import 'package:flutter/material.dart';

import '../models/chess_models.dart';
import '../services/settings_service.dart';
import '../services/sound_service.dart';

class SettingsScreen extends StatefulWidget {
  final SettingsService settingsService;

  const SettingsScreen({super.key, required this.settingsService});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.settingsService.settings.playerName,
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _save(AppSettings next) {
    SoundService.instance.soundEnabled = next.soundEnabled;
    SoundService.instance.hapticsEnabled = next.hapticsEnabled;
    widget.settingsService.updateSettings(next);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settingsService,
      builder: (context, _) {
        final s = widget.settingsService.settings;
        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Player Profile',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF81B64C),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Display Name (shown in P2P & history)',
                  filled: true,
                  fillColor: const Color(0xFF272522),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.check, color: Color(0xFF81B64C)),
                    onPressed: () {
                      final trimmed = _nameCtrl.text.trim();
                      _save(
                        s.copyWith(
                          playerName: trimmed.isEmpty ? 'Player' : trimmed,
                        ),
                      );
                      FocusScope.of(context).unfocus();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Player name updated')),
                      );
                    },
                  ),
                ),
                onSubmitted: (v) {
                  _save(
                    s.copyWith(
                      playerName: v.trim().isEmpty ? 'Player' : v.trim(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
              const Text(
                'Board Theme',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF81B64C),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: BoardTheme.presets.map((t) {
                  final selected = t.id == s.themeId;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _save(s.copyWith(themeId: t.id)),
                    child: Container(
                      width: 104,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF272522),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFF81B64C)
                              : Colors.white12,
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          SizedBox(
                            width: 44,
                            height: 44,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Container(
                                            color: t.lightSquare,
                                          ),
                                        ),
                                        Expanded(
                                          child: Container(color: t.darkSquare),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Container(color: t.darkSquare),
                                        ),
                                        Expanded(
                                          child: Container(
                                            color: t.lightSquare,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            t.name,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
              const Text(
                'Gameplay & Feedback',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF81B64C),
                ),
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                title: const Text('Sound effects'),
                activeThumbColor: const Color(0xFF81B64C),
                value: s.soundEnabled,
                onChanged: (v) => _save(s.copyWith(soundEnabled: v)),
              ),
              SwitchListTile(
                title: const Text('Haptic feedback'),
                activeThumbColor: const Color(0xFF81B64C),
                value: s.hapticsEnabled,
                onChanged: (v) => _save(s.copyWith(hapticsEnabled: v)),
              ),
              SwitchListTile(
                title: const Text('Show legal move dots'),
                activeThumbColor: const Color(0xFF81B64C),
                value: s.showLegalMoves,
                onChanged: (v) => _save(s.copyWith(showLegalMoves: v)),
              ),
              SwitchListTile(
                title: const Text('Show board coordinates (a-h, 1-8)'),
                activeThumbColor: const Color(0xFF81B64C),
                value: s.showCoordinates,
                onChanged: (v) => _save(s.copyWith(showCoordinates: v)),
              ),
              SwitchListTile(
                title: const Text('Live Evaluation Bar'),
                subtitle: const Text(
                  'Shown in vs Bot and Pass & Play games',
                  style: TextStyle(fontSize: 12, color: Colors.white60),
                ),
                activeThumbColor: const Color(0xFF81B64C),
                value: s.showEvalBar,
                onChanged: (v) => _save(s.copyWith(showEvalBar: v)),
              ),
              SwitchListTile(
                title: const Text('Auto-flip in Pass & Play'),
                activeThumbColor: const Color(0xFF81B64C),
                value: s.autoFlipPassAndPlay,
                onChanged: (v) => _save(s.copyWith(autoFlipPassAndPlay: v)),
              ),
            ],
          ),
        );
      },
    );
  }
}
