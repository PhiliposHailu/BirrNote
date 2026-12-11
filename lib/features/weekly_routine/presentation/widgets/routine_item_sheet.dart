import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../expense_entry/data/expense_providers.dart';
import '../../../settings/data/category_providers.dart';
import '../../data/routine_providers.dart';

class RoutineItemSheet extends ConsumerStatefulWidget {
  final WeeklyRoutineItem? existingItem;

  const RoutineItemSheet({super.key, this.existingItem});

  @override
  ConsumerState<RoutineItemSheet> createState() => _RoutineItemSheetState();
}

class _RoutineItemSheetState extends ConsumerState<RoutineItemSheet> {
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();

  String? _selectedCategory;
  String? _amountError;
  String? _daysError;
  late int _daysMask;

  @override
  void initState() {
    super.initState();
    if (widget.existingItem != null) {
      final item = widget.existingItem!;
      _titleController.text = item.title;
      _amountController.text = formatEditableAmount(item.amount);
      _selectedCategory = item.category;
      _daysMask = item.daysMask;
    } else {
      _daysMask = 0x1F; // Default Mon-Fri (bits 0..4)
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _toggleDay(int weekday) {
    final bit = WeekdayMask.forWeekday(weekday);
    setState(() {
      if ((_daysMask & bit) != 0) {
        _daysMask &= ~bit;
      } else {
        _daysMask |= bit;
      }
      _daysError = null;
    });
  }

  Future<void> _submit() async {
    final amount = parsePositiveMoney(_amountController.text);
    if (amount == null) {
      setState(() {
        _amountError = ref.read(trProvider('amount_required_error'));
      });
      return;
    }
    if (_daysMask == 0) {
      setState(() {
        _daysError = ref.read(trProvider('select_at_least_one_day'));
      });
      return;
    }

    final category = _selectedCategory ?? 'Others';
    final logic = ref.read(routineLogicProvider);

    if (widget.existingItem != null) {
      await logic.updateRoutineItem(
        id: widget.existingItem!.id,
        title: _titleController.text,
        amount: amount,
        category: category,
        daysMask: _daysMask,
        isEnabled: widget.existingItem!.isEnabled,
      );
    } else {
      await logic.addRoutineItem(
        title: _titleController.text,
        amount: amount,
        category: category,
        daysMask: _daysMask,
      );
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final categoriesStream = ref.watch(categoryNamesStreamProvider);
    final colorScheme = Theme.of(context).colorScheme;

    final dayLabels = [
      ref.watch(trProvider('mon_short')),
      ref.watch(trProvider('tue_short')),
      ref.watch(trProvider('wed_short')),
      ref.watch(trProvider('thu_short')),
      ref.watch(trProvider('fri_short')),
      ref.watch(trProvider('sat_short')),
      ref.watch(trProvider('sun_short')),
    ];

    return Padding(
      padding: EdgeInsets.only(
        bottom: bottomInset,
        left: 20,
        right: 20,
        top: 20,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existingItem != null
                    ? ref.watch(trProvider('edit_routine'))
                    : ref.watch(trProvider('add_routine')),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),

              TextField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: ref.watch(trProvider('routine_title')),
                  hintText: ref.watch(trProvider('routine_title_hint')),
                ),
              ),
              const SizedBox(height: 14),

              TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) {
                  if (_amountError != null) {
                    setState(() => _amountError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: ref.watch(trProvider('amount_etb')),
                  prefixText: 'ETB ',
                  prefixStyle: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                  errorText: _amountError,
                ),
              ),
              const SizedBox(height: 14),

              categoriesStream.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    Text('${ref.watch(trProvider('error_prefix'))}$e'),
                data: (categories) {
                  final list = List<String>.from(categories);
                  if (_selectedCategory == null ||
                      !list.contains(_selectedCategory)) {
                    _selectedCategory = list.isNotEmpty ? list.first : 'Others';
                  }
                  return DropdownButtonFormField<String>(
                    initialValue: _selectedCategory,
                    decoration: InputDecoration(
                      labelText: ref.watch(trProvider('category_label')),
                    ),
                    items: list
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedCategory = val);
                    },
                  );
                },
              ),
              const SizedBox(height: 18),

              Text(
                ref.watch(trProvider('days_of_week')),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),

              // Quick Presets
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(ref.watch(trProvider('weekdays_preset'))),
                    selected: _daysMask == 0x1F,
                    onSelected: (_) => setState(() {
                      _daysMask = 0x1F;
                      _daysError = null;
                    }),
                  ),
                  ChoiceChip(
                    label: Text(ref.watch(trProvider('every_day_preset'))),
                    selected: _daysMask == 0x7F,
                    onSelected: (_) => setState(() {
                      _daysMask = 0x7F;
                      _daysError = null;
                    }),
                  ),
                  ChoiceChip(
                    label: Text(ref.watch(trProvider('weekend_preset'))),
                    selected: _daysMask == 0x60,
                    onSelected: (_) => setState(() {
                      _daysMask = 0x60;
                      _daysError = null;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Mon..Sun 44x44dp selector buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(7, (index) {
                  final weekday = index + 1;
                  final selected = WeekdayMask.matches(_daysMask, weekday);
                  return InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => _toggleDay(weekday),
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected
                            ? colorScheme.primary
                            : colorScheme.surfaceContainerHighest.withValues(
                                alpha: 0.5,
                              ),
                      ),
                      child: Text(
                        dayLabels[index],
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: selected
                              ? colorScheme.onPrimary
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  );
                }),
              ),
              if (_daysError != null) ...[
                const SizedBox(height: 6),
                Text(
                  _daysError!,
                  style: TextStyle(color: colorScheme.error, fontSize: 12),
                ),
              ],
              const SizedBox(height: 22),

              FilledButton(
                onPressed: _submit,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  ref.watch(trProvider('save')),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
