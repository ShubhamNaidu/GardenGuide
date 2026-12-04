import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../plants/application/garden_providers.dart';
import '../application/analysis_providers.dart';
import '../data/analysis_repository.dart';
import '../domain/analysis.dart';

/// The answer to a photo check, laid out as cards, with "Save" at the bottom.
class AnalysisScreen extends ConsumerWidget {
  const AnalysisScreen({super.key, required this.analysisId});

  final int analysisId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final analysis = ref.watch(analysisProvider(analysisId));
    return Scaffold(
      appBar: AppBar(title: const Text('Plant check')),
      body: analysis.when(
        loading: () =>
            const Center(child: CircularProgressIndicator.adaptive()),
        error: (error, _) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(analysisProvider(analysisId)),
        ),
        data: (analysis) => _Result(analysis: analysis),
      ),
    );
  }
}

class _Result extends ConsumerStatefulWidget {
  const _Result({required this.analysis});

  final PlantAnalysis analysis;

  @override
  ConsumerState<_Result> createState() => _ResultState();
}

class _ResultState extends ConsumerState<_Result> {
  late final Set<int> _chosen = {
    for (var i = 0; i < widget.analysis.result.actions.length; i++) i,
  };
  late final _nickname = TextEditingController(
    text: widget.analysis.result.species?.commonName ?? '',
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final analysis = widget.analysis;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final (plant, tasks) = await ref
          .read(analysisRepositoryProvider)
          .save(
            analysis.id,
            plantId: analysis.plantId,
            nickname: analysis.plantId == null ? _nickname.text : null,
            actionIndexes: _chosen.toList()..sort(),
          );
      // The server changed the plant, its tasks, history and photo: refresh
      // everything that shows them.
      ref.read(plantsProvider.notifier).upsert(plant);
      ref
        ..invalidate(openTasksProvider)
        ..invalidate(plantEventsProvider(plant.id))
        ..invalidate(plantPhotoProvider(plant.id))
        ..invalidate(plantAnalysesProvider(plant.id));
      if (!mounted) return;
      showMessage(
        context,
        tasks == 0
            ? 'Saved to ${plant.nickname}'
            : 'Saved to ${plant.nickname} with $tasks new ${tasks == 1 ? 'task' : 'tasks'}',
      );
      context.go(Routes.plantDetail(plant.id));
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final analysis = widget.analysis;
    final result = analysis.result;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _Photo(analysisId: analysis.id),
        const SizedBox(height: 16),
        if (!result.isPlant)
          _NoticeCard(
            icon: Icons.help_outline,
            title: "That doesn't look like a plant",
            message: result.retakeTip ?? 'Try a photo of your plant\'s leaves.',
            action: FilledButton.icon(
              onPressed: () => context.pushReplacement(Routes.camera),
              icon: const Icon(Icons.photo_camera),
              label: const Text('Try another photo'),
            ),
          )
        else ...[
          if (!result.imageQualityOk)
            _NoticeCard(
              icon: Icons.photo_camera_outlined,
              title: 'A clearer photo would help',
              message:
                  result.retakeTip ?? 'Try daylight and get a little closer.',
            ),
          if (result.species != null)
            _SpeciesCard(
              species: result.species!,
              alternatives: result.alternatives,
              stage: result.maturityStage?.label,
              catalogName: analysis.catalogMatchName,
            ),
          if (result.health != null)
            _HealthCard(health: result.health!, trend: result.trendNote),
          if (result.needsExpert)
            const _NoticeCard(
              icon: Icons.support_agent,
              title: 'Worth asking an expert',
              message: 'This looks serious or unclear. A local nursery or plant expert can check it in person.',
            ),
          if (result.toxicityNote != null)
            _NoticeCard(
              icon: Icons.pets,
              title: 'Pets and children',
              message: result.toxicityNote!,
            ),
          if (result.issues.isNotEmpty) ...[
            const SectionHeader('What we noticed'),
            for (final issue in result.issues) _IssueTile(issue: issue),
          ],
          if (result.actions.isNotEmpty) ...[
            SectionHeader(
              analysis.saved
                  ? 'Suggested next steps'
                  : 'Next steps to add as tasks',
            ),
            for (final (index, action) in result.actions.indexed)
              CheckboxListTile.adaptive(
                value: _chosen.contains(index),
                onChanged: analysis.saved
                    ? null
                    : (on) => setState(
                        () => on == true
                            ? _chosen.add(index)
                            : _chosen.remove(index),
                      ),
                secondary: Icon(action.category.icon),
                title: Text(action.title),
                subtitle: Text('${action.whenLabel} · ${action.detail}'),
              ),
          ],
          if (result.careSummary != null)
            _CareCard(summary: result.careSummary!),
          const SizedBox(height: 16),
          _saveSection(context),
        ],
        const SizedBox(height: 16),
        _UsageNote(analysis: analysis),
      ],
    );
  }

  Widget _saveSection(BuildContext context) {
    final analysis = widget.analysis;
    if (analysis.saved && analysis.plantId != null) {
      return OutlinedButton.icon(
        onPressed: () => context.go(Routes.plantDetail(analysis.plantId!)),
        icon: const Icon(Icons.check_circle_outline),
        label: const Text('Saved. Open the plant'),
      );
    }
    final plants = ref.watch(plantsProvider).value ?? const [];
    final existing = plants.where((p) => p.id == analysis.plantId).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (existing == null) ...[
          TextField(
            controller: _nickname,
            maxLength: 60,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Name for your plant',
              hintText: 'e.g. Monty',
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (_error != null) ...[
          ErrorBanner(_error!),
          const SizedBox(height: 12),
        ],
        SubmitButton(
          label: existing == null
              ? 'Add to My Plants'
              : 'Save to ${existing.nickname}',
          busy: _saving,
          onPressed: _save,
        ),
      ],
    );
  }
}

class _Photo extends ConsumerWidget {
  const _Photo({required this.analysisId});

  final int analysisId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(analysisPhotoProvider(analysisId)).value;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 240,
        child: bytes == null
            ? ColoredBox(color: Theme.of(context).colorScheme.surfaceContainer)
            : Image.memory(
                bytes,
                fit: BoxFit.cover,
                semanticLabel: 'The photo that was checked',
              ),
      ),
    );
  }
}

class _SpeciesCard extends StatelessWidget {
  const _SpeciesCard({
    required this.species,
    required this.alternatives,
    this.stage,
    this.catalogName,
  });

  final SpeciesGuess species;
  final List<SpeciesGuess> alternatives;
  final String? stage;
  final String? catalogName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    species.commonName,
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
                Chip(
                  label: Text('${species.confidencePercent} sure'),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            Text(
              species.scientificName,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
            if (stage != null) Text(stage!, style: theme.textTheme.labelLarge),
            if (alternatives.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Could also be: ${alternatives.map((a) => '${a.commonName} (${a.confidencePercent})').join(', ')}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (catalogName != null) ...[
              const SizedBox(height: 8),
              Text(
                'In our catalog as "$catalogName". Saving adds its care guide.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HealthCard extends StatelessWidget {
  const _HealthCard({required this.health, this.trend});

  final Health health;
  final String? trend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = health.status.color(theme.colorScheme);
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            // A ring that fills up to the health score.
            SizedBox.square(
              dimension: 72,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: health.score / 100,
                    strokeWidth: 8,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.15),
                  ),
                  Center(
                    child: Text(
                      '${health.score}',
                      style: theme.textTheme.titleLarge,
                      semanticsLabel: 'Health ${health.score} out of 100',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    health.status.label,
                    style: theme.textTheme.titleMedium?.copyWith(color: color),
                  ),
                  Text(health.summary),
                  if (trend != null) ...[
                    const SizedBox(height: 4),
                    Text(trend!, style: theme.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IssueTile extends StatelessWidget {
  const _IssueTile({required this.issue});

  final Issue issue;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        Icons.report_gmailerrorred,
        color: issue.severity == 'severe' ? colors.error : colors.tertiary,
      ),
      title: Text(issue.name),
      subtitle: Text(
        '${issue.visualEvidence}\n'
        'Likelihood: ${issue.likelihood} · Severity: ${issue.severity}',
      ),
      isThreeLine: true,
    );
  }
}

class _CareCard extends StatelessWidget {
  const _CareCard({required this.summary});

  final CareSummary summary;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget row(IconData icon, String text) => ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: colors.primary),
      title: Text(text),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Care basics'),
        row(Icons.water_drop_outlined, summary.water),
        row(Icons.wb_sunny_outlined, summary.light),
        row(Icons.opacity, summary.humidity),
        row(Icons.thermostat, summary.temperature),
      ],
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.filled(
      color: theme.colorScheme.secondaryContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(message),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        ),
      ),
    );
  }
}

/// What this answer cost: a reminder that every AI call uses tokens.
class _UsageNote extends StatelessWidget {
  const _UsageNote({required this.analysis});

  final PlantAnalysis analysis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cost = analysis.estimatedCostUsd < 0.01
        ? 'under \$0.01'
        : 'about \$${analysis.estimatedCostUsd.toStringAsFixed(2)}';
    return Text(
      'Checked by ${analysis.model} · ${analysis.inputTokens} input + '
      '${analysis.outputTokens} output tokens · $cost. '
      'AI can be wrong: check the soil and the leaves yourself too.',
      textAlign: TextAlign.center,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
