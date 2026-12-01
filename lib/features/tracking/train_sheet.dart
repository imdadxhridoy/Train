import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/train.dart';
import '../../shared/config.dart';
import '../../shared/l10n/generated/app_localizations.dart';
import '../../shared/providers.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';
import 'live_view.dart';

/// Bottom sheet for a train. Demo trains always show the DEMO badge, live
/// (crowdsourced) trains the LIVE badge with how many passengers reported.
Future<void> showTrainSheet(BuildContext context, TrainPosition train) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => TrainSheet(trainId: train.id),
    );

class TrainSheet extends ConsumerWidget {
  const TrainSheet({super.key, required this.trainId});
  final String trainId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final lang = ref.watch(languageProvider);
    final fmt = Fmt(lang);
    final net = ref.watch(networkProvider);
    final palette = MapPalette.of(context);
    final snap = ref.watch(trainSnapshotProvider).value;
    final train = snap?.trains.where((t) => t.id == trainId).firstOrNull;
    if (train == null) return const SizedBox(height: 120);
    String name(String? k) => k == null ? '' : (net.station(k)?.displayName(lang) ?? k);
    final live = snap!.source == TrainDataSourceKind.live;
    final near = net.nearestStations(train.position, limit: 1, maxMeters: 20000).firstOrNull;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (live)
              LiveBadge(text: l.liveBadge)
            else
              Chip(
                backgroundColor: palette.demo,
                side: BorderSide.none,
                label: Text(l.demoBadge, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(live ? liveTrainTitle(l, fmt, train) : train.label,
                  style: Theme.of(context).textTheme.titleLarge),
            ),
          ]),
          const SizedBox(height: 8),
          if (train.originKey != null && train.destinationKey != null)
            Text('${name(train.originKey)} → ${name(train.destinationKey)}'),
          if (live) ...[
            if (near != null) Text(l.liveNear(near.station.displayName(lang))),
            Text(l.liveSpeed(fmt.digits(train.speedKmh.round()))),
            Text(l.liveReporters(fmt.digits(train.reporterCount ?? 1))),
            Text(l.updatedAt(fmt.clock(train.timestamp))),
            const SizedBox(height: 8),
            Text(l.liveSourceNote, style: Theme.of(context).textTheme.bodySmall),
          ] else ...[
            Text(l.trainProgress(fmt.digits(((train.progress ?? 0) * 100).round()))),
            Text(l.trainSpeed(fmt.digits(train.speedKmh.round()))),
            const SizedBox(height: 8),
            Text(l.demoBanner, style: TextStyle(color: palette.demo, fontWeight: FontWeight.w600)),
          ],
          if (FeatureFlags.audio && ref.watch(settingsProvider).soundEnabled)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                onPressed: () => ref.read(audioServiceProvider).playHorn(),
                icon: const Icon(Icons.volume_up),
                label: Text(l.hornPlay),
              ),
            ),
        ]),
      ),
    );
  }
}
