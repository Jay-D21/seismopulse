import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/export/session_exporter.dart';
import '../../core/state/app_providers.dart';
import '../../core/storage/biometric_session.dart';
import '../../core/storage/readiness_engine.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/ibi_tachogram.dart';
import '../../shared/widgets/metric_widgets.dart';
import '../../shared/widgets/oscilloscope_view.dart';
import '../../shared/widgets/poincare_plot.dart';

class VaultScreen extends ConsumerStatefulWidget {
  const VaultScreen({super.key});

  @override
  ConsumerState<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends ConsumerState<VaultScreen> {
  CaptureMode? _modeFilter;

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(vaultSessionsProvider);
    final readiness = ref.watch(readinessSummaryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Biometric Vault',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          sessionsAsync.whenOrNull(
                data: (sessions) => sessions.isEmpty
                    ? null
                    : PopupMenuButton<String>(
                        tooltip: 'Export Vault',
                        icon: const Icon(Icons.ios_share_rounded),
                        color: AppColors.surfaceElevated,
                        onSelected: (choice) async {
                          try {
                            if (choice == 'csv') {
                              await SessionExporter.shareCsv(sessions);
                            } else {
                              await SessionExporter.shareAllMarkdown(sessions);
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Export failed: $e')),
                              );
                            }
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'csv',
                            child: Text('Export All as CSV'),
                          ),
                          PopupMenuItem(
                            value: 'md',
                            child: Text('Export All as Markdown'),
                          ),
                        ],
                      ),
              ) ??
              const SizedBox.shrink(),
        ],
      ),
      body: sessionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text(
            'Could not load local vault: $err',
            style: const TextStyle(color: AppColors.crimson),
          ),
        ),
        data: (sessions) {
          final rmssdTrend = sessions
              .where((s) => s.rmssd > 0)
              .take(14)
              .map((s) => s.rmssd)
              .toList()
              .reversed
              .toList();
          final bpmTrend = sessions
              .where((s) => s.bpm > 0)
              .take(14)
              .map((s) => s.bpm)
              .toList()
              .reversed
              .toList();

          final filtered = _modeFilter == null
              ? sessions
              : sessions.where((s) => s.mode == _modeFilter).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              _ReadinessCard(readiness: readiness),
              if (rmssdTrend.length >= 2 || bpmTrend.length >= 2) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (rmssdTrend.length >= 2)
                      Expanded(
                        child: _TrendCard(
                          title: 'RMSSD Trend',
                          latest: '${rmssdTrend.last.toStringAsFixed(0)} ms',
                          values: rmssdTrend,
                          color: AppColors.mint,
                        ),
                      ),
                    if (rmssdTrend.length >= 2 && bpmTrend.length >= 2)
                      const SizedBox(width: 12),
                    if (bpmTrend.length >= 2)
                      Expanded(
                        child: _TrendCard(
                          title: 'Heart Rate',
                          latest: '${bpmTrend.last.toStringAsFixed(0)} BPM',
                          values: bpmTrend,
                          color: AppColors.cyan,
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'RECORDED SESSIONS (${filtered.length})',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: AppColors.textMuted,
                    ),
                  ),
                  if (sessions.isNotEmpty)
                    TextButton(
                      onPressed: () => _confirmClear(context, ref),
                      child: const Text(
                        'Clear Vault',
                        style: TextStyle(color: AppColors.crimson, fontSize: 12),
                      ),
                    ),
                ],
              ),
              if (sessions.isNotEmpty) ...[
                const SizedBox(height: 4),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterPill(
                        label: 'All',
                        selected: _modeFilter == null,
                        onTap: () => setState(() => _modeFilter = null),
                      ),
                      const SizedBox(width: 8),
                      for (final mode in CaptureMode.values) ...[
                        _FilterPill(
                          label: mode.label,
                          selected: _modeFilter == mode,
                          onTap: () => setState(() => _modeFilter = mode),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              if (sessions.isEmpty)
                Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.sd_storage_outlined,
                        size: 38,
                        color: AppColors.textMuted,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'Your Local Vault is Empty',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Run a Chest SCG or Optical PPG scan in Pulse Lab to save waveforms, HRV metrics, and build your 14-day Readiness baseline.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              else if (filtered.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    'No ${_modeFilter!.label} sessions recorded yet.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                ...filtered.map(
                  (s) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _SessionTile(
                      session: s,
                      onTap: () => _openDetailSheet(context, s),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: const Text('Clear Local Vault?'),
        content: const Text(
          'All locally stored SCG, PPG, and Coherence sessions will be permanently deleted from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.crimson),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(vaultSessionsProvider.notifier).clearAll();
    }
  }

  void _openDetailSheet(BuildContext context, BiometricSession session) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _SessionDetailSheet(session: session),
    );
  }
}

class _SessionDetailSheet extends ConsumerStatefulWidget {
  const _SessionDetailSheet({required this.session});

  final BiometricSession session;

  @override
  ConsumerState<_SessionDetailSheet> createState() =>
      _SessionDetailSheetState();
}

class _SessionDetailSheetState extends ConsumerState<_SessionDetailSheet> {
  late final TextEditingController _notesCtrl;
  bool _showTachogram = false;

  @override
  void initState() {
    super.initState();
    _notesCtrl = TextEditingController(text: widget.session.notes);
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveNotes() async {
    if (widget.session.id == null) return;
    await ref
        .read(vaultSessionsProvider.notifier)
        .updateNotes(widget.session.id!, _notesCtrl.text.trim());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Session note saved locally.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final hasCardio = session.bpm > 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${session.mode.label}${session.isSimulated ? ' (Sim)' : ''}',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      DateFormat('EEE, MMM d · HH:mm')
                          .format(session.createdAt),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                SqiBadge(sqi: session.sqi),
              ],
            ),
            const SizedBox(height: 16),
            if (session.waveformPreview.length >= 4) ...[
              OscilloscopeView(
                waveform: session.waveformPreview,
                height: 124,
              ),
              const SizedBox(height: 12),
            ],
            if (session.ibiMs.length >= 3) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ChoiceChip(
                    label: const Text('Poincaré'),
                    selected: !_showTachogram,
                    onSelected: (_) => setState(() => _showTachogram = false),
                    selectedColor: AppColors.mint.withValues(alpha: 0.2),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('IBI Rhythm'),
                    selected: _showTachogram,
                    onSelected: (_) => setState(() => _showTachogram = true),
                    selectedColor: AppColors.cyan.withValues(alpha: 0.2),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (!_showTachogram)
                PoincarePlot(ibiMs: session.ibiMs, height: 150)
              else
                IbiTachogramView(ibiMs: session.ibiMs, height: 170),
              const SizedBox(height: 14),
            ],
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _MiniStat(
                  'BPM',
                  hasCardio ? session.bpm.toStringAsFixed(1) : 'Paced',
                ),
                _MiniStat(
                  'RMSSD',
                  session.rmssd > 0
                      ? '${session.rmssd.toStringAsFixed(1)} ms'
                      : '—',
                ),
                _MiniStat(
                  'SDNN',
                  session.sdnn > 0
                      ? '${session.sdnn.toStringAsFixed(1)} ms'
                      : '—',
                ),
                _MiniStat('pNN50', '${session.pnn50.toStringAsFixed(1)}%'),
                _MiniStat('LF/HF', session.lfHf.toStringAsFixed(2)),
                _MiniStat(
                  'Resp',
                  session.respRate > 0
                      ? '${session.respRate.toStringAsFixed(1)} BrPM'
                      : '—',
                ),
                _MiniStat(
                  'Coherence',
                  '${(session.coherenceScore * 100).toStringAsFixed(0)}%',
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Session Notes (morning rest, post-run, coffee...)',
                filled: true,
                fillColor: AppColors.obsidian,
                suffixIcon: IconButton(
                  tooltip: 'Save note',
                  icon: const Icon(Icons.check_circle_outline,
                      color: AppColors.mint),
                  onPressed: _saveNotes,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      if (session.id != null) {
                        await ref
                            .read(vaultSessionsProvider.notifier)
                            .updateNotes(session.id!, _notesCtrl.text.trim());
                      }
                      try {
                        await SessionExporter.shareMarkdown(
                          session.copyWith(notes: _notesCtrl.text.trim()),
                        );
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Share error: $e')),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: const Text('Markdown'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      if (session.id != null) {
                        await ref
                            .read(vaultSessionsProvider.notifier)
                            .updateNotes(session.id!, _notesCtrl.text.trim());
                      }
                      try {
                        await SessionExporter.shareCsv([
                          session.copyWith(notes: _notesCtrl.text.trim()),
                        ]);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('CSV share error: $e')),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.table_chart_outlined, size: 18),
                    label: const Text('CSV'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Delete session',
                  onPressed: () async {
                    if (session.id != null) {
                      await ref
                          .read(vaultSessionsProvider.notifier)
                          .deleteSession(session.id!);
                    }
                    if (context.mounted) Navigator.pop(context);
                  },
                  icon: const Icon(Icons.delete_outline,
                      color: AppColors.crimson),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.mint.withValues(alpha: 0.2),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: selected ? AppColors.mint : AppColors.textSecondary,
      ),
    );
  }
}

class _ReadinessCard extends StatelessWidget {
  const _ReadinessCard({required this.readiness});

  final ReadinessSummary readiness;

  @override
  Widget build(BuildContext context) {
    final score = readiness.score;
    final accent = score >= 80
        ? AppColors.mint
        : score >= 58
            ? AppColors.cyan
            : score > 0
                ? AppColors.amber
                : AppColors.textMuted;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.surface,
            accent.withValues(alpha: 0.08),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.14),
                  border: Border.all(color: accent, width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  score > 0 ? score.toStringAsFixed(0) : '--',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: accent,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'READINESS · ${readiness.statusLabel.toUpperCase()}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      readiness.baselineRmssd > 0
                          ? '14d Baseline: ${readiness.baselineRmssd.toStringAsFixed(0)} ms RMSSD · ${readiness.baselineBpm.toStringAsFixed(0)} BPM'
                          : 'Awaiting baseline sessions',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            readiness.insight,
            style: const TextStyle(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({
    required this.title,
    required this.latest,
    required this.values,
    required this.color,
  });

  final String title;
  final String latest;
  final List<double> values;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            latest,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: color,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
          const SizedBox(height: 8),
          TrendSparkline(values: values, color: color, height: 38),
        ],
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session, required this.onTap});

  final BiometricSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = switch (session.mode) {
      CaptureMode.scg => AppColors.mint,
      CaptureMode.ppg => AppColors.cyan,
      CaptureMode.coherence => AppColors.violet,
    };

    final primaryText = session.bpm > 0
        ? '${session.bpm.toStringAsFixed(0)} BPM'
        : 'Paced Breath';
    final secondaryText = session.rmssd > 0
        ? '· RMSSD ${session.rmssd.toStringAsFixed(0)} ms'
        : '· Coherence ${(session.coherenceScore * 100).toStringAsFixed(0)}%';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Text(
                session.mode.shortTag,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        primaryText,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        secondaryText,
                        style: TextStyle(
                          fontSize: 13,
                          color: session.rmssd > 0
                              ? AppColors.mint
                              : AppColors.cyan,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${DateFormat('MMM d, HH:mm').format(session.createdAt)} · ${session.durationSec}s · SQI ${session.sqi.toStringAsFixed(0)}%${session.isSimulated ? ' · SIM' : ''}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.obsidian,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}
