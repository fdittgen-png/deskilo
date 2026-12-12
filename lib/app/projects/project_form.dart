// SPDX-License-Identifier: AGPL-3.0-or-later
part of 'projects.dart';

class _ProjectForm extends ConsumerStatefulWidget {
  const _ProjectForm({
    required this.scope,
    required this.currency,
    required this.project,
    required this.day,
    required this.activity,
    this.old,
  });
  final _Scope scope;
  final String currency;
  final _Row? project, old;
  final DateTime day;
  final bool activity;
  @override
  ConsumerState<_ProjectForm> createState() => _ProjectFormState();
}

class _ProjectFormState extends ConsumerState<_ProjectForm> {
  final input = <String, TextEditingController>{};
  late final data = widget.project == null ? <String, dynamic>{} : _data(widget.project!);
  late final current = widget.activity ? widget.old ?? <String, dynamic>{} : data;
  late String? customer = data['customer'] as String?,
      supplier = widget.old?['supplier'] as String?,
      resource = widget.old?['resource'] as String?;
  late String kind = widget.old?['kind'] as String? ?? 'Time';
  late bool visible = widget.old?['visible'] as bool? ?? true;
  late DateTime day = DateTime.tryParse((current[widget.activity ? 'day' : 'from'] ?? '') as String) ?? widget.day;
  late DateTime? end = DateTime.tryParse((current['end'] ?? '') as String);
  late DateTime due =
      DateTime.tryParse((current['due'] ?? '') as String) ?? DateTime(day.year, day.month, day.day + 30);
  late int start = widget.old?['start'] as int? ?? 540;
  String? error;
  String duration = 'Days';
  late String locale;
  String text(String key) => input[key]?.text.trim() ?? '';
  TextEditingController field(String key) => input.putIfAbsent(key, () {
    final initial = current[key];
    return TextEditingController(
      text: initial == null
          ? (key == 'minutes' ? '60' : '')
          : ['budget', 'rate', 'buy'].contains(key)
          ? amountInputText(initial as int, currency: widget.currency, locale: locale)
          : initial.toString(),
    );
  });
  @override
  void dispose() {
    for (final c in input.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _words(context);
    final format = ref.watch(appFormatProvider);
    locale = format.locale;
    final a = widget.activity;
    final id = widget.scope.id;
    final customers = ref.watch(billingCustomersProvider(id));
    final buyers = {
      for (final p in customers.value ?? const <Never>[])
        if (!p.archived) p.subjectId: p.displayName,
    };
    final purchases =
        ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.purchases) &&
        ref.watch(myPermissionsProvider).contains(WorkspacePermission.managePurchases);
    final suppliers = purchases && a ? ref.watch(suppliersProvider(id)) : null;
    final vendors = {
      for (final p in suppliers?.value ?? const <Never>[])
        if (p.isActive) p.id: p.name,
    };
    final places = <String, String>{};
    if (a && ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.placeBooking)) {
      for (final level in ref.watch(levelsProvider).value ?? const <Never>[]) {
        places[level.id] = level.name;
        final plan = ref.watch(floorPlanProvider(level.id)).value;
        if (plan != null) {
          for (final o in plan.offices) {
            places[o.id] = '${level.name} / ${o.name}';
          }
          for (final d in plan.desks) {
            places[d.id] = '${places[d.officeId]} / ${d.name}';
          }
          for (final s in plan.seats) {
            places[s.id] = '${places[s.deskId]} / ${s.name}';
          }
        }
      }
    }
    Widget entry(String key, String label, {bool number = false, bool amount = false}) => TextField(
      controller: field(key),
      keyboardType: number || amount ? TextInputType.numberWithOptions(decimal: amount) : TextInputType.text,
      decoration: InputDecoration(
        labelText: t(label),
        suffixText: amount ? widget.currency : null,
        border: const OutlineInputBorder(),
      ),
    );
    Widget pick(
      String label,
      Map<String, String> values,
      String? value,
      ValueChanged<String?>? update, {
      bool optional = false,
    }) => DropdownButtonFormField<String>(
      key: ValueKey((label, value)),
      initialValue: values.containsKey(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: t(label), border: const OutlineInputBorder()),
      items: [
        if (optional) const DropdownMenuItem(value: '', child: Text('—')),
        for (final x in values.entries)
          DropdownMenuItem(
            value: x.key,
            child: Text(x.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: update == null ? null : (v) => setState(() => update(v == '' ? null : v)),
    );
    Widget date(String label, DateTime? value, ValueChanged<DateTime> update) => OutlinedButton.icon(
      icon: const Icon(Icons.calendar_today_outlined, size: 17),
      label: Text('${t(label)}  ${value == null ? '—' : _dayLabel(context, isoDay(value))}'),
      onPressed: () async {
        final result = await showDatePicker(
          context: context,
          initialDate: value ?? day,
          firstDate: DateTime(1900),
          lastDate: DateTime(2200),
        );
        if (result != null && mounted) setState(() => update(result));
      },
    );
    final previous = <String, _Row>{
      if (a)
        for (final e in _entries(widget.project!))
          if (e['kind'] == 'Time') e['type'] as String: e,
    };
    int? read(String key) =>
        text(key).isEmpty ? 0 : format.readAmount(text(key), currency: widget.currency, allowNegative: false).minor;
    void invalid() => setState(() => error = t('Check dates, amounts and required fields'));
    void save() {
      final name = text('name');
      if (name.isEmpty || name.length > 120) return invalid();
      if (!a) {
        final budget = read('budget');
        final hours = int.tryParse(text('hours').isEmpty ? '0' : text('hours'));
        if (!buyers.containsKey(customer) ||
            hours == null ||
            hours < 0 ||
            budget == null ||
            text('category').isEmpty ||
            end?.isBefore(day) == true)
          return invalid();
        if (widget.project != null &&
            _entries(widget.project!).any((e) {
              final d = DateTime.parse(e['day'] as String);
              return d.isBefore(day) || end?.isBefore(d) == true;
            }))
          return invalid();
        Navigator.pop(context, <String, dynamic>{
          'name': name,
          'category': text('category'),
          'customer': customer,
          'client': buyers[customer],
          'from': isoDay(day),
          'end': end == null ? null : isoDay(end!),
          'budget': budget,
          'hours': hours,
        });
        return;
      }
      final minutes = int.tryParse(text('minutes'));
      final rate = kind == 'Purchase' || kind == 'Event' ? 0 : read('rate');
      final buy = supplier == null ? 0 : read('buy');
      final type = text('type');
      if (minutes == null ||
          minutes <= 0 ||
          minutes > 1440 ||
          rate == null ||
          buy == null ||
          due.isBefore(day) ||
          (kind == 'Time' && type.isEmpty) ||
          (kind == 'Sale' && rate == 0) ||
          (kind == 'Purchase' && buy == 0) ||
          (supplier != null && (!vendors.containsKey(supplier) || buy == 0)) ||
          (resource != null && !places.containsKey(resource)) ||
          day.isBefore(DateTime.parse(data['from'] as String)) ||
          (data['end'] != null && day.isAfter(DateTime.parse(data['end'] as String))))
        return invalid();
      final hourly = kind == 'Time';
      int total(int value) => hourly ? (value * minutes + 30) ~/ 60 : value;
      final price = total(rate);
      final cost = total(buy);
      if ((supplier != null && cost == 0) || (rate > 0 && price == 0)) return invalid();
      final line = StandaloneLine(
        description: hourly ? '$name · $type · $minutes min' : name,
        quantity: hourly ? (minutes / 60).toStringAsFixed(6) : '1',
        unitCode: hourly ? 'hour' : 'piece',
        unitLabel: hourly ? 'h' : 'pc',
        unEceCode: hourly ? 'HUR' : 'C62',
        unitPrice: amountInputText(rate, currency: widget.currency, locale: 'en'),
      );
      Navigator.pop(context, <String, dynamic>{
        'id': current['id'] ?? newRequestId(),
        'name': name,
        'kind': kind,
        'type': hourly ? type : t(kind),
        'day': isoDay(day),
        'start': start,
        'minutes': minutes,
        'visible': visible,
        'rate': rate,
        'price': price,
        'cost': cost,
        'buy': buy,
        'due': isoDay(due),
        'supplier': supplier,
        'business': vendors[supplier],
        'resource': resource,
        'room': places[resource],
        'line': line.toWire(),
      });
    }

    return AlertDialog(
      title: Text(
        t(
          a
              ? 'Activity'
              : widget.project == null
              ? 'New project'
              : 'Project',
        ),
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 600,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              entry('name', 'Name'),
              if (!a) ...[
                if (customers.isLoading) const LinearProgressIndicator(),
                pick(
                  'Customer',
                  buyers,
                  customer,
                  widget.project != null && _docs(widget.project!).isNotEmpty ? null : (v) => customer = v,
                ),
                if (customers.hasError || buyers.isEmpty) Text(t('Check billing customers')),
                entry('category', 'Category'),
                Wrap(
                  spacing: 6,
                  children: [
                    date('Start', day, (v) => day = v),
                    date('End', end, (v) => end = v),
                    if (end != null)
                      IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(() => end = null)),
                  ],
                ),
                Row(
                  children: [
                    Expanded(child: entry('length', 'Duration', number: true)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: pick(
                        'Unit',
                        {
                          for (final u in ['Days', 'Weeks', 'Months']) u: t(u),
                        },
                        duration,
                        (v) => duration = v!,
                      ),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () {
                    final n = int.tryParse(text('length'));
                    if (n == null || n < 1 || n > 1200) return invalid();
                    final next = duration == 'Months'
                        ? DateTime(
                            day.year,
                            day.month + n,
                            day.day.clamp(1, DateTime(day.year, day.month + n + 1, 0).day),
                          )
                        : DateTime(day.year, day.month, day.day + n * (duration == 'Weeks' ? 7 : 1));
                    if (next.year > 2199) return invalid();
                    setState(() => end = DateTime(next.year, next.month, next.day - 1));
                  },
                  child: Text(t('Calculate end date')),
                ),
                entry('hours', 'Hour limit', number: true),
                entry('budget', 'Sales budget (net)', amount: true),
              ] else ...[
                pick(
                  'Activity',
                  {
                    for (final k in ['Time', 'Event', 'Sale', if (purchases) 'Purchase']) k: t(k),
                  },
                  kind,
                  (v) => kind = v!,
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    date('Date', day, (v) {
                      day = v;
                      due = DateTime(v.year, v.month, v.day + 30);
                    }),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.schedule),
                      label: Text(_time(start)),
                      onPressed: () async {
                        final v = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(hour: start ~/ 60, minute: start % 60),
                        );
                        if (v != null && mounted) setState(() => start = v.hour * 60 + v.minute);
                      },
                    ),
                  ],
                ),
                entry('minutes', 'Minutes', number: true),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('Show on calendar')),
                  value: visible,
                  onChanged: (v) => setState(() => visible = v),
                ),
                if (places.isNotEmpty || resource != null)
                  pick('Resource (reserve separately)', places, resource, (v) => resource = v, optional: true),
                if (kind == 'Time') ...[
                  if (previous.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final x in previous.entries)
                          ActionChip(
                            label: Text(x.key),
                            onPressed: () {
                              field('type').text = x.key;
                              field('rate').text = amountInputText(
                                x.value['rate'] as int,
                                currency: widget.currency,
                                locale: locale,
                              );
                            },
                          ),
                      ],
                    ),
                  entry('type', 'Work type'),
                ],
                if (kind == 'Time' || kind == 'Sale') ...[
                  entry('rate', kind == 'Time' ? 'Hourly rate (net)' : 'Sales total (net)', amount: true),
                  date('Due', due, (v) => due = v),
                ],
                if (purchases) ...[
                  pick('Supplier · Deskilo or external', vendors, supplier, (v) => supplier = v, optional: true),
                  if (suppliers?.hasError == true) Text(t('Check suppliers')),
                  if (supplier != null)
                    entry(
                      'buy',
                      kind == 'Time' ? 'Supplier hourly cost (gross)' : 'Supplier total (gross)',
                      amount: true,
                    ),
                ],
              ],
              if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(onPressed: save, child: Text(MaterialLocalizations.of(context).saveButtonLabel)),
      ],
    );
  }
}
