import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/parsers/live_parser.dart';
import '../../domain/entities/timetable.dart';
import '../../domain/usecases/schedule_estimator.dart';
import '../../domain/entities/train.dart';
import '../../domain/usecases/timetable_search.dart';
import '../../shared/l10n/generated/app_localizations.dart';
import '../../shared/providers.dart';
import '../../shared/theme/app_theme.dart';
import '../../services/location_service.dart';
import '../../shared/utils/formatters.dart';
import 'estimates_view.dart';
import 'share_controller.dart';
import 'train_sheet.dart';

/// Trains tab when crowdsourced live tracking is configured.
class LiveTrackingView extends ConsumerWidget {
  const LiveTrackingView({super.key, required this.onStartDemo});
  final VoidCallback onStartDemo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final fmt = Fmt(ref.watch(languageProvider));
    final snapAsync = ref.watch(trainSnapshotProvider);
    final snap = snapAsync.value;
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final fresh = ref.watch(stalenessPolicyProvider).evaluate(snap?.fetchedAt, now);

    return ListView(padding: const EdgeInsets.all(16), children: [
      const ShareCard(),
      const SizedBox(height: 12),
      Text(l.liveSourceNote, style: theme.textTheme.bodySmall),
      const SizedBox(height: 8),
      if (snap != null && fresh == Freshness.stale)
        Row(children: [
          Icon(Icons.cloud_off, size: 18, color: theme.colorScheme.error),
          const SizedBox(width: 6),
          Expanded(
              child: Text(l.liveDisconnected,
                  style: TextStyle(color: theme.colorScheme.error))),
        ]),
      const SizedBox(height: 8),
      if (snapAsync.hasError)
        Padding(padding: const EdgeInsets.all(16), child: Text(l.trainsError))
      else if (snap == null)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 8),
            Text(l.trainsLoading),
          ]),
        )
      else if (snap.isEmpty)
        Padding(padding: const EdgeInsets.all(16), child: Text(l.liveEmpty))
      else
        for (final t in snap.trains) LiveTrainCard(train: t, fmt: fmt),
      const EstimatesSection(),
      const SizedBox(height: 16),
      Center(
        child: TextButton.icon(
          icon: const Icon(Icons.science),
          label: Text(l.startDemo),
          onPressed: onStartDemo,
        ),
      ),
    ]);
  }
}

String liveTrainTitle(AppLocalizations l, Fmt fmt, TrainPosition t) =>
    t.label == t.id ? l.trainNumberLabel(fmt.digits(t.id)) : fmt.digits(t.label);

class LiveTrainCard extends ConsumerWidget {
  const LiveTrainCard({super.key, required this.train, required this.fmt});
  final TrainPosition train;
  final Fmt fmt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final palette = MapPalette.of(context);
    final lang = ref.watch(languageProvider);
    final near = ref
        .watch(networkProvider)
        .nearestStations(train.position, limit: 1, maxMeters: 20000)
        .firstOrNull;
    final t = train;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: palette.live,
          child: const Icon(Icons.train, color: Colors.white),
        ),
        title: Row(children: [
          Flexible(
            child: Text(liveTrainTitle(l, fmt, t),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 8),
          LiveBadge(text: l.liveBadge),
        ]),
        subtitle: Text([
          [
            if (near != null) l.liveNear(near.station.displayName(lang)),
            l.liveSpeed(fmt.digits(t.speedKmh.round())),
          ].join(' · '),
          '${l.liveReporters(fmt.digits(t.reporterCount ?? 1))} · ${l.updatedAt(fmt.clock(t.timestamp))}',
        ].join('\n')),
        isThreeLine: true,
        trailing: IconButton(
          tooltip: l.showOnMap,
          icon: const Icon(Icons.map),
          onPressed: () {
            ref.read(homeTabProvider.notifier).go(HomeTab.map);
            ref.read(mapCommandProvider.notifier).send(MapCommand.focus(t.position, zoom: 11));
          },
        ),
        onTap: () => showTrainSheet(context, t),
      ),
    );
  }
}

class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
            color: MapPalette.of(context).live, borderRadius: BorderRadius.circular(6)),
        child: Text(text,
            style: const TextStyle(
                color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
      );
}

/// "I'm on a train" card: start/stop sharing and its current status.
class ShareCard extends ConsumerWidget {
  const ShareCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final fmt = Fmt(ref.watch(languageProvider));
    final share = ref.watch(shareControllerProvider);
    final controller = ref.read(shareControllerProvider.notifier);

    if (!share.active) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FilledButton.icon(
          icon: const Icon(Icons.share_location),
          label: Text(l.shareOnTrain),
          onPressed: () => startSharingFlow(context, ref),
        ),
        if (share.status == ShareStatus.permissionDenied)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l.sharingPermission, style: TextStyle(color: theme.colorScheme.error)),
          )
        else if (share.status == ShareStatus.error)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l.sharingError, style: TextStyle(color: theme.colorScheme.error)),
          ),
      ]);
    }

    final number = share.trainNumber!;
    final title = _labelOf(ref, number) ?? l.trainNumberLabel(fmt.digits(number));
    final (icon, text, warn) = switch (share.status) {
      ShareStatus.waitingFix => (Icons.gps_not_fixed, l.sharingWaitingFix, false),
      ShareStatus.offTrack => (Icons.wrong_location, l.sharingOffTrack, true),
      ShareStatus.error => (Icons.error_outline, l.sharingError, true),
      _ => (Icons.share_location, l.sharingActive(fmt.digits(title)), false),
    };
    final bg = warn ? theme.colorScheme.errorContainer : theme.colorScheme.primaryContainer;
    final fg = warn ? theme.colorScheme.onErrorContainer : theme.colorScheme.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: fg),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w600))),
        ]),
        if (share.lastSent != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 34),
            child: Text(l.updatedAt(fmt.clock(share.lastSent!)),
                style: TextStyle(color: fg, fontSize: 12)),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            icon: const Icon(Icons.stop_circle_outlined),
            label: Text(l.shareStop),
            onPressed: controller.stop,
          ),
        ),
      ]),
    );
  }
}

String? _labelOf(WidgetRef ref, String number) {
  final e = (ref.read(timetableProvider).value ?? const <TimetableEntry>[])
      .where((e) => e.trainNumber == number)
      .firstOrNull;
  if (e == null) return null;
  final lang = ref.read(languageProvider);
  return '$number · ${(lang == 'bn' && e.nameBn != null) ? e.nameBn! : e.nameEn}';
}

/// Pick a train, confirm consent, then start sharing.
Future<void> startSharingFlow(BuildContext context, WidgetRef ref) async {
  final number = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _TrainPicker(),
  );
  if (number == null || !context.mounted) return;
  final l = AppLocalizations.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.share_location),
      title: Text(l.shareConsentTitle),
      content: Text(l.shareConsentBody),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.shareConsentAgree)),
      ],
    ),
  );
  if (ok != true) return;
  await ref.read(shareControllerProvider.notifier).start(number);
}

class _TrainPicker extends ConsumerStatefulWidget {
  const _TrainPicker();
  @override
  ConsumerState<_TrainPicker> createState() => _TrainPickerState();
}

class _TrainPickerState extends ConsumerState<_TrainPicker> {
  String _q = '';

  /// null = still locating; empty = located but nothing matched or no fix.
  List<TrainGuess>? _guesses;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  /// Match the phone's position against where each train should be (allowing
  /// for delays), so the user usually just taps the top suggestion.
  Future<void> _locate() async {
    final outcome = await ref.read(locationServiceProvider).getCurrentLocation();
    if (!mounted) return;
    if (outcome is! LocationGranted) {
      setState(() => _guesses = const []);
      return;
    }
    final guesses =
        ref.read(scheduleEstimatorProvider).guessTrains(outcome.point, DateTime.now());
    setState(() => _guesses = guesses.take(3).toList());
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final lang = ref.watch(languageProvider);
    final fmt = Fmt(lang);
    final net = ref.watch(networkProvider);
    final entries = ref.watch(timetableProvider).value ?? const <TimetableEntry>[];
    final q = asciiDigits(_q.trim()).toLowerCase();
    final matches = [for (final e in entries) if (timetableMatches(e, _q)) e];
    final typedNumber = q.replaceAll(' ', '');
    final offerNumber = LiveFeedSchema.isValidTrainNumber(typedNumber) &&
        RegExp(r'\d').hasMatch(typedNumber) &&
        !entries.any((e) => e.trainNumber.toLowerCase() == typedNumber);
    String place(String name, String? key) =>
        key != null ? (net.station(key)?.displayName(lang) ?? name) : name;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.75,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.pickTrainTitle, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: l.pickTrainHint,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _q = v),
                ),
              ]),
            ),
            Expanded(
              child: ListView(children: [
                if (_q.trim().isEmpty) ..._nearYou(context, l, fmt, lang, entries, place),
                if (offerNumber)
                  ListTile(
                    leading: const Icon(Icons.pin),
                    title: Text(l.useTrainNumber(fmt.digits(typedNumber))),
                    onTap: () => Navigator.pop(context, typedNumber),
                  ),
                for (final e in matches)
                  ListTile(
                    leading: const Icon(Icons.train),
                    title: Text(
                        '${fmt.digits(e.trainNumber)} · ${(lang == 'bn' && e.nameBn != null) ? e.nameBn! : e.nameEn}'),
                    subtitle: Text(
                        '${place(e.originName, e.originKey)} → ${place(e.destinationName, e.destinationKey)}'),
                    onTap: () => Navigator.pop(context, e.trainNumber),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _nearYou(BuildContext context, AppLocalizations l, Fmt fmt, String lang,
      List<TimetableEntry> entries, String Function(String, String?) place) {
    final theme = Theme.of(context);
    final g = _guesses;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Text(l.nearYouTitle,
          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
    );
    if (g == null) {
      return [
        header,
        ListTile(
          leading: const SizedBox.square(
              dimension: 24, child: CircularProgressIndicator(strokeWidth: 2)),
          title: Text(l.nearYouLocating),
        ),
      ];
    }
    if (g.isEmpty) {
      return [
        header,
        ListTile(dense: true, title: Text(l.nearYouNone)),
        const Divider(),
      ];
    }
    return [
      header,
      for (final guess in g)
        for (final e in entries.where((e) => e.trainNumber == guess.trainNumber).take(1))
          ListTile(
            leading: Icon(Icons.my_location, color: theme.colorScheme.primary),
            title: Text(
                '${fmt.digits(e.trainNumber)} · ${(lang == 'bn' && e.nameBn != null) ? e.nameBn! : e.nameEn}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${place(e.originName, e.originKey)} → '
                '${place(e.destinationName, e.destinationKey)}\n'
                '${guess.delay.inMinutes < 10 ? l.guessOnTime : l.guessLate(fmt.digits('${(guess.delay.inMinutes / 5).round() * 5}'))}'),
            isThreeLine: true,
            onTap: () => Navigator.pop(context, e.trainNumber),
          ),
      const Divider(),
    ];
  }
}
