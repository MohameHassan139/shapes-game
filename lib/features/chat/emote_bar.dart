import 'dart:async';

import 'package:flutter/material.dart';

/// The 16 curated reactions that everyone gets, friend or stranger.
///
/// Quick, translatable, and unmoderatable-by-construction — which is the whole
/// point when the audience skews young.
const kEmotes = [
  '👍', '👏', '😂', '😮', '😢', '😎', '🔥', '💪',
  '❤️', '🎉', '🤔', '😅', '🙏', '⚡', '🎯', '🤝',
];

/// Rate limit: 4 per 10 seconds, then a 15 second cooldown. Emote spam is the
/// main way emotes get weaponised, and the cooldown is the whole mitigation.
class EmoteBar extends StatefulWidget {
  const EmoteBar({super.key, required this.onEmote});

  final void Function(String emote) onEmote;

  @override
  State<EmoteBar> createState() => _EmoteBarState();
}

class _EmoteBarState extends State<EmoteBar> {
  final _recent = <DateTime>[];
  DateTime? _cooldownUntil;
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  bool get _blocked =>
      _cooldownUntil != null && DateTime.now().isBefore(_cooldownUntil!);

  void _tap(String emote) {
    if (_blocked) return;
    final now = DateTime.now();
    _recent
      ..removeWhere((t) => now.difference(t) > const Duration(seconds: 10))
      ..add(now);

    if (_recent.length > 4) {
      setState(() {
        _cooldownUntil = now.add(const Duration(seconds: 15));
        _recent.clear();
      });
      _tick?.cancel();
      _tick = Timer(const Duration(seconds: 15), () {
        if (mounted) setState(() => _cooldownUntil = null);
      });
      return;
    }
    widget.onEmote(emote);
  }

  @override
  Widget build(BuildContext context) {
    final blocked = _blocked;
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        itemCount: kEmotes.length,
        separatorBuilder: (_, __) => const SizedBox(width: 4),
        itemBuilder: (context, i) => Opacity(
          opacity: blocked ? 0.35 : 1,
          child: InkWell(
            onTap: blocked ? null : () => _tap(kEmotes[i]),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 44,
              alignment: Alignment.center,
              child: Text(kEmotes[i], style: const TextStyle(fontSize: 24)),
            ),
          ),
        ),
      ),
    );
  }
}
