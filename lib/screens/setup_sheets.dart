import 'dart:math';

import 'package:flutter/material.dart';

import '../models/chess_models.dart';
import '../services/settings_service.dart';
import 'game_screen.dart';

Future<void> showBotSetupSheet(
  BuildContext context,
  SettingsService settingsService,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF262421),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _BotSetupSheet(settingsService: settingsService),
  );
}

Future<void> showPassAndPlaySetupSheet(
  BuildContext context,
  SettingsService settingsService,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF262421),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _PassAndPlaySetupSheet(settingsService: settingsService),
  );
}

class _BotSetupSheet extends StatefulWidget {
  final SettingsService settingsService;
  const _BotSetupSheet({required this.settingsService});

  @override
  State<_BotSetupSheet> createState() => _BotSetupSheetState();
}

class _BotSetupSheetState extends State<_BotSetupSheet> {
  BotProfile _selectedBot = BotProfile.presets[2];
  TimeControl _selectedTime = TimeControl.presets[5]; // 10 min
  PlayerSide _side = PlayerSide.white;

  void _start() {
    final bool playerPlaysWhite = switch (_side) {
      PlayerSide.white => true,
      PlayerSide.black => false,
      PlayerSide.random => Random().nextBool(),
    };
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GameScreen(
          mode: GameMode.vsBot,
          settingsService: widget.settingsService,
          botProfile: _selectedBot,
          timeControl: _selectedTime,
          localPlayerIsWhite: playerPlaysWhite,
          whiteName: playerPlaysWhite
              ? widget.settingsService.settings.playerName
              : _selectedBot.name,
          blackName: playerPlaysWhite
              ? _selectedBot.name
              : widget.settingsService.settings.playerName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.55,
        maxChildSize: 0.94,
        expand: false,
        builder: (context, controller) {
          return Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Play vs Computer',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    const Text(
                      'Choose Bot',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...BotProfile.presets.map((bot) {
                      final selected = bot.id == _selectedBot.id;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: selected
                              ? const Color(0xFF393632)
                              : const Color(0xFF302E2B),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? const Color(0xFF81B64C)
                                : Colors.white10,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: ListTile(
                          onTap: () => setState(() => _selectedBot = bot),
                          leading: CircleAvatar(
                            backgroundColor: bot.accentColor.withValues(
                              alpha: 0.22,
                            ),
                            child: Icon(bot.icon, color: bot.accentColor),
                          ),
                          title: Row(
                            children: [
                              Text(
                                bot.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black38,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${bot.rating}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF81B64C),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            bot.tagline,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white60,
                            ),
                          ),
                          trailing: selected
                              ? const Icon(
                                  Icons.check_circle,
                                  color: Color(0xFF81B64C),
                                )
                              : null,
                        ),
                      );
                    }),
                    const SizedBox(height: 12),
                    const Text(
                      'Play As',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _SideSelector(
                      selected: _side,
                      onChanged: (s) => setState(() => _side = s),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Time Control',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _TimeControlGrid(
                      selected: _selectedTime,
                      onChanged: (tc) => setState(() => _selectedTime = tc),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF81B64C),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _start,
                    icon: const Icon(Icons.play_arrow_rounded, size: 28),
                    label: Text(
                      'Play ${_selectedBot.name} (${_selectedBot.rating})',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PassAndPlaySetupSheet extends StatefulWidget {
  final SettingsService settingsService;
  const _PassAndPlaySetupSheet({required this.settingsService});

  @override
  State<_PassAndPlaySetupSheet> createState() => _PassAndPlaySetupSheetState();
}

class _PassAndPlaySetupSheetState extends State<_PassAndPlaySetupSheet> {
  late final TextEditingController _whiteCtrl;
  late final TextEditingController _blackCtrl;
  TimeControl _selectedTime = TimeControl.presets[5];
  late bool _autoFlip;

  @override
  void initState() {
    super.initState();
    _whiteCtrl = TextEditingController(
      text: widget.settingsService.settings.playerName,
    );
    _blackCtrl = TextEditingController(text: 'Player 2');
    _autoFlip = widget.settingsService.settings.autoFlipPassAndPlay;
  }

  @override
  void dispose() {
    _whiteCtrl.dispose();
    _blackCtrl.dispose();
    super.dispose();
  }

  void _start() {
    final white = _whiteCtrl.text.trim().isEmpty
        ? 'White'
        : _whiteCtrl.text.trim();
    final black = _blackCtrl.text.trim().isEmpty
        ? 'Black'
        : _blackCtrl.text.trim();

    widget.settingsService.updateSettings(
      widget.settingsService.settings.copyWith(autoFlipPassAndPlay: _autoFlip),
    );

    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GameScreen(
          mode: GameMode.passAndPlay,
          settingsService: widget.settingsService,
          timeControl: _selectedTime,
          localPlayerIsWhite: true,
          whiteName: white,
          blackName: black,
          autoFlipOverride: _autoFlip,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 12,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Center(
                child: Text(
                  'Pass & Play (Same Device)',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _whiteCtrl,
                decoration: InputDecoration(
                  labelText: 'White Player',
                  prefixIcon: const Icon(
                    Icons.circle,
                    color: Color(0xFFEEEED2),
                    size: 16,
                  ),
                  filled: true,
                  fillColor: const Color(0xFF302E2B),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _blackCtrl,
                decoration: InputDecoration(
                  labelText: 'Black Player',
                  prefixIcon: const Icon(
                    Icons.circle,
                    color: Color(0xFF1F1D1B),
                    size: 16,
                  ),
                  filled: true,
                  fillColor: const Color(0xFF302E2B),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-flip board each turn'),
                subtitle: const Text(
                  'Best when passing one phone back and forth',
                  style: TextStyle(fontSize: 12, color: Colors.white60),
                ),
                activeThumbColor: const Color(0xFF81B64C),
                value: _autoFlip,
                onChanged: (v) => setState(() => _autoFlip = v),
              ),
              const SizedBox(height: 8),
              const Text(
                'Time Control',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 8),
              _TimeControlGrid(
                selected: _selectedTime,
                onChanged: (tc) => setState(() => _selectedTime = tc),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF81B64C),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _start,
                  icon: const Icon(Icons.people_alt_rounded),
                  label: const Text(
                    'Start Match',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SideSelector extends StatelessWidget {
  final PlayerSide selected;
  final ValueChanged<PlayerSide> onChanged;

  const _SideSelector({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _chip('White', PlayerSide.white, const Color(0xFFEEEED2), Colors.black),
        const SizedBox(width: 8),
        _chip(
          'Random',
          PlayerSide.random,
          const Color(0xFF55524E),
          Colors.white,
        ),
        const SizedBox(width: 8),
        _chip('Black', PlayerSide.black, const Color(0xFF1F1D1B), Colors.white),
      ],
    );
  }

  Widget _chip(String label, PlayerSide side, Color badgeBg, Color badgeFg) {
    final isSelected = selected == side;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onChanged(side),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF393632)
                : const Color(0xFF302E2B),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? const Color(0xFF81B64C) : Colors.white12,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: badgeBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white30),
                ),
                child: side == PlayerSide.random
                    ? Icon(Icons.shuffle, size: 10, color: badgeFg)
                    : null,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimeControlGrid extends StatelessWidget {
  final TimeControl selected;
  final ValueChanged<TimeControl> onChanged;

  const _TimeControlGrid({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: TimeControl.presets.map((tc) {
        final isSelected = tc.id == selected.id;
        return ChoiceChip(
          label: Text('${tc.label} · ${tc.category}'),
          selected: isSelected,
          onSelected: (_) => onChanged(tc),
          selectedColor: const Color(0xFF81B64C),
          backgroundColor: const Color(0xFF302E2B),
          labelStyle: TextStyle(
            color: isSelected ? Colors.white : Colors.white70,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            fontSize: 12.5,
          ),
          side: BorderSide(
            color: isSelected ? const Color(0xFF81B64C) : Colors.white12,
          ),
        );
      }).toList(),
    );
  }
}
