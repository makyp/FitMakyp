import 'package:flutter/material.dart';

import '../../../app_scope.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/common.dart';
import '../../morning/morning_log.dart';
import '../domain/week_insights.dart';
import 'week_screen.dart';

const _monthNames = [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
  'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
];

/// Colores de las marcas del calendario.
const _waterColor = Color(0xFF4F8FD9);
const _morningColor = Color(0xFFF2A54E);
const _recordColor = Color(0xFF3FB68B);

/// Calendario mensual: qué días entrenaste y qué más registraste. Se puede ir a meses anteriores.
class MonthScreen extends StatefulWidget {
  const MonthScreen({super.key, this.initialMonth});
  final DateTime? initialMonth;

  @override
  State<MonthScreen> createState() => _MonthScreenState();
}

class _MonthScreenState extends State<MonthScreen> {
  late DateTime _month = _monthOf(widget.initialMonth ?? DateTime.now());
  DateTime? _selected;

  static DateTime _monthOf(DateTime d) => DateTime(d.year, d.month);

  bool get _isCurrent => _month == _monthOf(DateTime.now());

  void _shift(int delta) {
    final next = DateTime(_month.year, _month.month + delta);
    if (next.isAfter(_monthOf(DateTime.now()))) return;
    setState(() {
      _month = next;
      _selected = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.history, scope.body, scope.habits]),
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final data = insightsData(scope);
        final m = monthSummary(data, _month);
        final today = dateOnly(DateTime.now());
        bool morning(DateTime d) => MorningLog.doneOn(scope.store, d);
        final mornings = m.days.where((d) => morning(d.day)).length;
        final selected = _selected == null ? null : m.days.where((d) => d.day == _selected).firstOrNull;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Mi calendario'),
            actions: [
              if (!_isCurrent)
                TextButton(
                  onPressed: () => setState(() {
                    _month = _monthOf(DateTime.now());
                    _selected = null;
                  }),
                  child: const Text('Hoy'),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('month_prev'),
                    tooltip: 'Mes anterior',
                    onPressed: () => _shift(-1),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Text('${_monthNames[_month.month - 1]} ${_month.year}',
                        textAlign: TextAlign.center, style: t.titleLarge),
                  ),
                  IconButton(
                    key: const ValueKey('month_next'),
                    tooltip: 'Mes siguiente',
                    onPressed: _isCurrent ? null : () => _shift(1),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              // Deslizar a los lados también cambia de mes.
              GestureDetector(
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v > 200) _shift(-1);
                  if (v < -200) _shift(1);
                },
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                    child: _Grid(
                      summary: m,
                      today: today,
                      selected: _selected,
                      morning: morning,
                      plannedRest: (d) => scope.plans.active.dayForWeekday(d.weekday)?.isTraining == false,
                      onTap: (d) => setState(() => _selected = _selected == d ? null : d),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Wrap(
                alignment: WrapAlignment.center,
                spacing: 14,
                runSpacing: 6,
                children: [
                  _Key(fill: true, label: 'Entrené'),
                  _Key(color: _morningColor, label: 'Hipopresivos'),
                  _Key(color: _waterColor, label: 'Meta de agua'),
                  _Key(color: _recordColor, label: 'Medidas o fotos'),
                ],
              ),
              if (selected != null) ...[
                const SizedBox(height: 14),
                DayCard(
                  key: ValueKey('day_${selected.day}'),
                  d: selected,
                  plan: scope.plans.active,
                  waterGoal: data.waterGoal,
                  habitsCount: data.habitsCount,
                  morning: morning(selected.day),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => WeekScreen(initialDay: selected.day))),
                  icon: const Icon(Icons.view_week_rounded, size: 18),
                  label: const Text('Ver esa semana completa'),
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text('Toca un día para ver todo lo que registraste.',
                      textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: FmColors.muted)),
                ),
              SectionTitle('Resumen de ${_monthNames[_month.month - 1].toLowerCase()}'),
              Row(
                children: [
                  Expanded(child: StatTile(value: '${m.workouts}', label: 'Días entrenando', highlight: true)),
                  const SizedBox(width: 8),
                  Expanded(child: StatTile(value: formatDurationShort(m.time), label: 'Entrenando')),
                  const SizedBox(width: 8),
                  Expanded(child: StatTile(value: '${m.bestStreak}', label: 'Mejor racha')),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: StatTile(value: '$mornings', label: 'Hipopresivos')),
                  const SizedBox(width: 8),
                  Expanded(child: StatTile(value: '${m.waterGoalDays}', label: 'Días con agua')),
                  const SizedBox(width: 8),
                  Expanded(child: StatTile(value: '${m.checkins}', label: 'Registros diarios')),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({
    required this.summary,
    required this.today,
    required this.selected,
    required this.morning,
    required this.plannedRest,
    required this.onTap,
  });
  final MonthSummary summary;
  final DateTime today;
  final DateTime? selected;
  final bool Function(DateTime) morning;
  final bool Function(DateTime) plannedRest;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final offset = summary.month.weekday - 1;
    return Column(
      children: [
        Row(
          children: [
            for (final d in ['L', 'M', 'X', 'J', 'V', 'S', 'D'])
              Expanded(child: Center(child: Text(d, style: t.labelSmall?.copyWith(color: FmColors.muted)))),
          ],
        ),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          childAspectRatio: 0.82,
          children: [
            for (var i = 0; i < offset; i++) const SizedBox(),
            for (final d in summary.days)
              _DayCell(
                key: ValueKey('cal_${d.day.day}'),
                d: d,
                isToday: d.day == today,
                future: d.day.isAfter(today),
                selected: d.day == selected,
                morning: morning(d.day),
                water: summary.waterGoal > 0 && d.glasses >= summary.waterGoal,
                rest: plannedRest(d.day),
                onTap: () => onTap(d.day),
              ),
          ],
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    super.key,
    required this.d,
    required this.isToday,
    required this.future,
    required this.selected,
    required this.morning,
    required this.water,
    required this.rest,
    required this.onTap,
  });
  final DayInsight d;
  final bool isToday, future, selected, morning, water, rest;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final trained = d.trained;
    final dots = [
      if (morning) _morningColor,
      if (water) _waterColor,
      if (d.record != null) _recordColor,
    ];
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: future ? null : onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: selected ? FmColors.lavender.withValues(alpha: 0.7) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: trained ? FmColors.primary : null,
                border: isToday ? Border.all(color: FmColors.primary, width: 2) : null,
              ),
              child: trained
                  ? Text('${d.day.day}',
                      style: t.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800))
                  : Text(
                      '${d.day.day}',
                      style: t.labelLarge?.copyWith(
                        color: future || rest ? FmColors.muted : FmColors.ink,
                        fontWeight: isToday ? FontWeight.w800 : null,
                      ),
                    ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final c in dots)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({this.color, this.fill = false, required this.label});
  final Color? color;
  final bool fill;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: fill ? 14 : 8,
            height: fill ? 14 : 8,
            decoration: BoxDecoration(color: fill ? FmColors.primary : color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ],
      );
}
