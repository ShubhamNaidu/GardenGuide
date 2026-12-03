import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../auth/application/auth_controller.dart';
import '../data/catalog_repository.dart';
import '../domain/recommendation.dart';
import 'catalog_screen.dart';

/// "Recommend for me": a few questions, then the AI picks plants from our
/// catalog that suit the answers, with a reason for each.
class RecommendScreen extends ConsumerStatefulWidget {
  const RecommendScreen({super.key});

  @override
  ConsumerState<RecommendScreen> createState() => _RecommendScreenState();
}

class _RecommendScreenState extends ConsumerState<RecommendScreen> {
  static const _places = ['Indoors', 'Balcony or windowsill outside', 'Garden'];
  static const _lights = [
    'Not much light',
    'Bright, but little direct sun',
    'A few hours of sun',
    'Sunny most of the day',
  ];
  static const _times = [
    'A few minutes a week',
    'About 15 minutes a week',
    'I enjoy daily care',
  ];
  static const _wishes = [
    'Green leaves',
    'Flowers',
    'Herbs to cook with',
    'Vegetables or fruit',
    'Cleaner air',
    'Something small',
  ];

  String? _place;
  String? _light;
  String? _time;
  late bool _hasPets = ref.read(authControllerProvider).value?.hasPets ?? false;
  final _wants = <String>{};
  final _extra = TextEditingController();

  bool _busy = false;
  String? _error;
  RecommendResult? _result;

  @override
  void dispose() {
    _extra.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_place == null || _light == null || _time == null) {
      setState(() => _error = 'Please answer the first three questions.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(catalogRepositoryProvider)
          .recommend(
            RecommendQuiz(
              place: _place!,
              light: _light!,
              timePerWeek: _time!,
              hasPets: _hasPets,
              wants: _wants.toList(),
              extra: _extra.text,
            ),
          );
      if (mounted) setState(() => _result = result);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Recommend for me')),
      body: SafeArea(
        child: result == null ? _quiz(context) : _results(context, result),
      ),
    );
  }

  Widget _choices(
    String question,
    List<String> options,
    String? value,
    ValueChanged<String> onPick,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(question),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final option in options)
                ChoiceChip(
                  label: Text(option),
                  selected: value == option,
                  onSelected: (_) => setState(() => onPick(option)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _quiz(BuildContext context) {
    return AbsorbPointer(
      absorbing: _busy,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _choices('Where will it live?', _places, _place, (v) => _place = v),
          _choices(
            'How much light is there?',
            _lights,
            _light,
            (v) => _light = v,
          ),
          _choices(
            'How much time can you give it?',
            _times,
            _time,
            (v) => _time = v,
          ),
          const SectionHeader('What would you like?'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final wish in _wishes)
                  FilterChip(
                    label: Text(wish),
                    selected: _wants.contains(wish),
                    onSelected: (on) => setState(
                      () => on ? _wants.add(wish) : _wants.remove(wish),
                    ),
                  ),
              ],
            ),
          ),
          SwitchListTile.adaptive(
            title: const Text('I have pets'),
            subtitle: const Text('Only pet-safe plants will be suggested'),
            value: _hasPets,
            onChanged: (on) => setState(() => _hasPets = on),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _extra,
                  maxLength: 300,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Anything else? (optional)',
                    hintText: 'e.g. I travel a lot',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  ErrorBanner(_error!),
                ],
                const SizedBox(height: 16),
                SubmitButton(
                  label: 'Find my plants',
                  busy: _busy,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _results(BuildContext context, RecommendResult result) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Card.filled(
          margin: const EdgeInsets.all(16),
          child: ListTile(
            leading: Icon(
              Icons.lightbulb_outline,
              color: theme.colorScheme.primary,
            ),
            title: Text(result.tip),
          ),
        ),
        if (result.picks.isEmpty)
          const ListTile(
            title: Text('No good matches. Try different answers.'),
          ),
        for (final pick in result.picks) ...[
          CatalogTile(
            plant: pick.plant,
            onTap: () => context.go(Routes.catalogDetail(pick.plant.id)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(72, 0, 16, 12),
            child: Text(pick.reason, style: theme.textTheme.bodyMedium),
          ),
        ],
        Padding(
          padding: const EdgeInsets.all(16),
          child: OutlinedButton.icon(
            onPressed: () => setState(() => _result = null),
            icon: const Icon(Icons.refresh),
            label: const Text('Change my answers'),
          ),
        ),
        Text(
          'Picked by ${result.model} · ${result.inputTokens} input + '
          '${result.outputTokens} output tokens',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
