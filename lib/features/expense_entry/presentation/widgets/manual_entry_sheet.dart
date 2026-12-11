import 'package:abushakir/abushakir.dart';
import 'package:ethiopian_datetime_picker/ethiopian_datetime_picker.dart'
    as et_picker;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/sms/sms_models.dart';
import '../../../../core/utils/calendar_type_provider.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../settings/data/category_providers.dart';
import '../../data/expense_providers.dart';

class ManualEntrySheet extends ConsumerStatefulWidget {
  final DateTime? initialDate;
  final Expense? existingExpense;
  final ParsedBankSms? initialSms;
  const ManualEntrySheet({
    super.key,
    this.initialDate,
    this.existingExpense,
    this.initialSms,
  });

  @override
  ConsumerState<ManualEntrySheet> createState() => _ManualEntrySheetState();
}

class _ManualEntrySheetState extends ConsumerState<ManualEntrySheet> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final _customDaysController = TextEditingController();

  String? _selectedCategory;
  String? _amountError;
  late DateTime _selectedDate;
  int _quantity = 1;
  bool _isAmortized = false;
  int _amortizeDays = 7;

  @override
  void initState() {
    super.initState();
    _amountController.addListener(_onAmountChanged);

    if (widget.existingExpense != null) {
      final expense = widget.existingExpense!;
      _amountController.text = expense.amount.toString();
      _noteController.text = expense.rawNote;
      _selectedCategory = expense.category;
      _quantity = expense.quantity;
      _selectedDate = expense.date;
      _checkExistingAmortization();
    } else if (widget.initialSms != null) {
      final sms = widget.initialSms!;
      _amountController.text = sms.amount.toStringAsFixed(2);
      _noteController.text = sms.merchant;
      _selectedCategory = sms.suggestedCategory;
      _selectedDate = sms.timestamp;
    } else {
      _selectedDate = widget.initialDate ?? DateTime.now();
    }
  }

  void _onAmountChanged() {
    if (_amountError != null) {
      setState(() => _amountError = null);
    } else if (_isAmortized) {
      setState(() {});
    }
  }

  Future<void> _checkExistingAmortization() async {
    if (widget.existingExpense != null) {
      final amort = await ref
          .read(expenseLogicProvider)
          .getAmortizationForExpense(widget.existingExpense!.id);
      if (amort != null && mounted) {
        setState(() {
          _isAmortized = true;
          _amortizeDays = amort.durationDays;
          if (![7, 14, 30].contains(_amortizeDays)) {
            _customDaysController.text = _amortizeDays.toString();
          }
        });
      }
    }
  }

  Future<void> _pickDate(CalendarType calendarType) async {
    if (calendarType == CalendarType.ethiopian) {
      final noonCurrent = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        12,
      );
      final etCurrent = EtDatetime.fromMillisecondsSinceEpoch(
        noonCurrent.millisecondsSinceEpoch,
      );
      final picked = await et_picker.showETDatePicker(
        context: context,
        initialDate: et_picker.ETDateTime(
          etCurrent.year,
          etCurrent.month,
          etCurrent.day,
        ),
        firstDate: et_picker.ETDateTime(2010, 1, 1),
        lastDate: et_picker.ETDateTime(2030, 13, 6),
      );
      if (picked != null && mounted) {
        final etDate = EtDatetime(
          year: picked.year,
          month: picked.month,
          day: picked.day,
        );
        final noon = DateTime.fromMillisecondsSinceEpoch(
          etDate.moment + 43200000,
        );
        setState(() {
          _selectedDate = DateTime(
            noon.year,
            noon.month,
            noon.day,
            _selectedDate.hour,
            _selectedDate.minute,
          );
        });
      }
    } else {
      final picked = await showDatePicker(
        context: context,
        initialDate: _selectedDate,
        firstDate: DateTime(2020),
        lastDate: DateTime(2030),
      );
      if (picked != null && mounted) {
        setState(() {
          _selectedDate = DateTime(
            picked.year,
            picked.month,
            picked.day,
            _selectedDate.hour,
            _selectedDate.minute,
          );
        });
      }
    }
  }

  String _formatDateLabel(DateTime date, CalendarType calendarType) {
    if (calendarType == CalendarType.ethiopian) {
      final noon = DateTime(date.year, date.month, date.day, 12);
      final et = EtDatetime.fromMillisecondsSinceEpoch(
        noon.millisecondsSinceEpoch,
      );
      return '${et.monthGeez ?? et.month} ${et.day}, ${et.year}';
    }
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  Future<void> _submit() async {
    final amount = parsePositiveMoney(_amountController.text);
    if (amount == null) {
      setState(() {
        _amountError = ref.read(trProvider('amount_required_error'));
      });
      return;
    }
    if (_selectedCategory == null) return;

    final amortizeDaysToPass = _isAmortized ? _amortizeDays : null;

    if (widget.existingExpense != null) {
      await ref
          .read(expenseLogicProvider)
          .editExpense(
            id: widget.existingExpense!.id,
            amount: amount,
            category: _selectedCategory!,
            quantity: _quantity,
            note: _noteController.text,
            date: _selectedDate,
            amortizeDays: amortizeDaysToPass,
          );
    } else {
      await ref
          .read(expenseLogicProvider)
          .addManualExpense(
            amount: amount,
            category: _selectedCategory!,
            quantity: _quantity,
            note: _noteController.text,
            date: _selectedDate,
            amortizeDays: amortizeDaysToPass,
            source: widget.initialSms?.source ?? 'manual',
            txnRef: widget.initialSms?.txnRef,
          );
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _amountController.removeListener(_onAmountChanged);
    _amountController.dispose();
    _noteController.dispose();
    _customDaysController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final categoriesStream = ref.watch(categoryNamesStreamProvider);
    final calendarType = ref.watch(calendarTypeProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        bottom: bottomInset,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existingExpense != null
                    ? ref.watch(trProvider('edit_expense'))
                    : ref.watch(trProvider('manual_entry')),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              if (widget.initialSms != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: widget.initialSms!.source == 'sms_telebirr'
                        ? Colors.teal.withValues(alpha: 0.14)
                        : Colors.purple.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: widget.initialSms!.source == 'sms_telebirr'
                          ? Colors.teal.withValues(alpha: 0.35)
                          : Colors.purple.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        widget.initialSms!.source == 'sms_telebirr'
                            ? Icons.phone_android_rounded
                            : Icons.account_balance_rounded,
                        size: 20,
                        color: widget.initialSms!.source == 'sms_telebirr'
                            ? Colors.teal
                            : Colors.purple,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.initialSms!.source == 'sms_telebirr'
                                  ? ref.watch(trProvider('telebirr_detected'))
                                  : ref.watch(trProvider('cbe_detected')),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color:
                                    widget.initialSms!.source == 'sms_telebirr'
                                    ? Colors.teal
                                    : Colors.purple,
                              ),
                            ),
                            if (widget.initialSms!.txnRef != null)
                              Text(
                                'Ref: ${widget.initialSms!.txnRef}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // AMOUNT INPUT (ETB badge, inline validation)
              TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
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

              // DYNAMIC CATEGORY DROPDOWN
              categoriesStream.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stack) => Text(
                  '${ref.watch(trProvider('error_loading_categories'))}$error',
                ),
                data: (categories) {
                  final List<String> availableCategories = List.from(
                    categories,
                  );
                  if (widget.existingExpense != null &&
                      !availableCategories.contains(
                        widget.existingExpense!.category,
                      )) {
                    availableCategories.add(widget.existingExpense!.category);
                  }

                  if (_selectedCategory == null ||
                      !availableCategories.contains(_selectedCategory)) {
                    _selectedCategory = availableCategories.isNotEmpty
                        ? availableCategories.first
                        : 'Others';
                  }

                  return DropdownButtonFormField<String>(
                    initialValue: _selectedCategory,
                    decoration: InputDecoration(
                      labelText: ref.watch(trProvider('category_label')),
                    ),
                    items: availableCategories.map((category) {
                      return DropdownMenuItem(
                        value: category,
                        child: Text(category),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _selectedCategory = value);
                      }
                    },
                  );
                },
              ),
              const SizedBox(height: 14),

              // DATE PICKER + QUANTITY ROW
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _pickDate(calendarType),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.45,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 18,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _formatDateLabel(_selectedDate, calendarType),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () => setState(
                          () => _quantity = _quantity > 1 ? _quantity - 1 : 1,
                        ),
                      ),
                      Text(
                        '$_quantity',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () => setState(() => _quantity++),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // OPTIONAL NOTE
              TextField(
                controller: _noteController,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: ref.watch(trProvider('note_optional')),
                  hintText: ref.watch(trProvider('eg_lunch')),
                ),
              ),
              const SizedBox(height: 14),

              // SPREAD COST (AMORTIZATION) SECTION
              Container(
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.35,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _isAmortized
                        ? colorScheme.primary.withValues(alpha: 0.5)
                        : colorScheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      title: Text(
                        ref.watch(trProvider('spread_cost')),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      subtitle: Text(
                        ref.watch(trProvider('spread_cost_desc')),
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: _isAmortized,
                      onChanged: (val) => setState(() => _isAmortized = val),
                    ),
                    if (_isAmortized) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Divider(height: 1),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ChoiceChip(
                                  label: Text(ref.watch(trProvider('days_7'))),
                                  selected: _amortizeDays == 7,
                                  onSelected: (sel) {
                                    if (sel) {
                                      setState(() => _amortizeDays = 7);
                                    }
                                  },
                                ),
                                ChoiceChip(
                                  label: Text(ref.watch(trProvider('days_14'))),
                                  selected: _amortizeDays == 14,
                                  onSelected: (sel) {
                                    if (sel) {
                                      setState(() => _amortizeDays = 14);
                                    }
                                  },
                                ),
                                ChoiceChip(
                                  label: Text(ref.watch(trProvider('days_30'))),
                                  selected: _amortizeDays == 30,
                                  onSelected: (sel) {
                                    if (sel) {
                                      setState(() => _amortizeDays = 30);
                                    }
                                  },
                                ),
                                ChoiceChip(
                                  label: Text(
                                    ref.watch(trProvider('custom_days')),
                                  ),
                                  selected: ![
                                    7,
                                    14,
                                    30,
                                  ].contains(_amortizeDays),
                                  onSelected: (sel) {
                                    if (sel) {
                                      setState(() {
                                        final customVal =
                                            int.tryParse(
                                              _customDaysController.text,
                                            ) ??
                                            5;
                                        _amortizeDays = customVal > 1
                                            ? customVal
                                            : 5;
                                      });
                                    }
                                  },
                                ),
                              ],
                            ),
                            if (![7, 14, 30].contains(_amortizeDays)) ...[
                              const SizedBox(height: 12),
                              TextField(
                                controller: _customDaysController,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText:
                                      '${ref.watch(trProvider('custom_days'))} (${ref.watch(trProvider('days_suffix'))})',
                                  hintText: 'e.g. 5, 21...',
                                  isDense: true,
                                ),
                                onChanged: (val) {
                                  final parsed = int.tryParse(val);
                                  if (parsed != null && parsed > 1) {
                                    setState(() => _amortizeDays = parsed);
                                  }
                                },
                              ),
                            ],
                            const SizedBox(height: 12),
                            Builder(
                              builder: (context) {
                                final amt =
                                    parsePositiveMoney(
                                      _amountController.text,
                                    ) ??
                                    0.0;
                                final burden = _amortizeDays > 0
                                    ? amt / _amortizeDays
                                    : 0.0;
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primaryContainer
                                        .withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.calendar_today_rounded,
                                        size: 18,
                                        color: colorScheme.primary,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${burden.toStringAsFixed(2)} ETB ${ref.watch(trProvider('per_day'))} ${ref.watch(trProvider('for_duration'))} $_amortizeDays ${ref.watch(trProvider('days_suffix'))}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),

              FilledButton(
                onPressed: _submit,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  ref.watch(trProvider('save_expense')),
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
