import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:prayer_displayer_app/models/prayer_time.dart';
import 'package:prayer_displayer_app/services/prayer_service.dart';

class PrayerTimesScreen extends StatefulWidget {
  const PrayerTimesScreen({super.key});

  @override
  State<PrayerTimesScreen> createState() => _PrayerTimesScreenState();
}

class _PrayerTimesScreenState extends State<PrayerTimesScreen> {
  final PrayerService _prayerService = PrayerService();
  final DateFormat _timeFormat = DateFormat('HH:mm');
  Timer? _clock;
  bool _isLoading = false;
  String? _error;
  DailyPrayers? _displayedPrayers;

  @override
  void initState() {
    super.initState();
    _loadPrayerTimes();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _loadPrayerTimes({bool forceRefresh = false}) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      if (forceRefresh) await _prayerService.clearCache();
      await _prayerService.getPrayerTimings();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _displayedPrayers = _prayerService.selectedDayPrayers;
      });
      _clock ??= Timer.periodic(const Duration(seconds: 30), (_) {
        if (_displayedPrayers != null && !_isLoading) {
          setState(() {});
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _changeDay(Future<DailyPrayers?> Function() selectDay) async {
    final prayers = await selectDay();
    if (mounted) setState(() => _displayedPrayers = prayers);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Prayer Times'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh prayer times',
            onPressed:
                _isLoading ? null : () => _loadPrayerTimes(forceRefresh: true),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => _loadPrayerTimes(forceRefresh: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: _buildContent(context),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (_isLoading) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(
              child: CircularProgressIndicator(
                  semanticsLabel: 'Loading prayer times')),
        ),
      ];
    }

    if (_error case final message?) {
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, color: colors.error, size: 28),
                const SizedBox(height: 12),
                Text('Prayer times unavailable',
                    style: theme.textTheme.titleLarge),
                const SizedBox(height: 6),
                Semantics(liveRegion: true, child: Text(message)),
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: _loadPrayerTimes,
                    child: const Text('Try again')),
              ],
            ),
          ),
        ),
      ];
    }

    final date = _prayerService.selectedDate;
    final now = DateTime.now();
    final isToday = DateUtils.isSameDay(date, now);
    final prayers = _displayedPrayers?.prayers ?? const <PrayerTime>[];
    final nextToday = isToday ? _nextPrayer(prayers, now) : null;
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final nextTomorrow = isToday && nextToday == null
        ? DailyPrayers.getForDate(_prayerService.rawPrayerData, tomorrow)
            ?.prayers
            .firstOrNull
        : null;

    return [
      if (nextToday != null || nextTomorrow != null) ...[
        _buildNextPrayer(context, nextToday ?? nextTomorrow!,
            isTomorrow: nextTomorrow != null),
        const SizedBox(height: 20),
      ],
      Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isToday ? 'Today' : DateFormat.EEEE().format(date),
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    DateFormat.yMMMMd().format(date),
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_left),
            tooltip: 'Previous day',
            onPressed: _prayerService.hasPreviousDay()
                ? () => _changeDay(_prayerService.previousDay)
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Next day',
            onPressed: _prayerService.hasNextDay()
                ? () => _changeDay(_prayerService.nextDay)
                : null,
          ),
        ],
      ),
      if (!isToday)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => _changeDay(_prayerService.goToToday),
            icon: const Icon(Icons.today_outlined),
            label: const Text('Back to today'),
          ),
        ),
      if (_prayerService.currentCity case final city?)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            [
              city,
              if (_prayerService.currentCountry case final country?) country
            ].join(', '),
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
        ),
      const SizedBox(height: 16),
      if (prayers.isEmpty)
        const Text('No prayer times available for this date.')
      else
        Card(
          child: Column(
            children: [
              for (var index = 0; index < prayers.length; index++) ...[
                if (index > 0)
                  const Divider(height: 1, indent: 16, endIndent: 16),
                _buildPrayerRow(context, prayers[index],
                    isNext: identical(prayers[index], nextToday)),
              ],
            ],
          ),
        ),
    ];
  }

  PrayerTime? _nextPrayer(List<PrayerTime> prayers, DateTime now) {
    final currentMinute =
        DateTime(now.year, now.month, now.day, now.hour, now.minute);
    for (final prayer in prayers) {
      final time = _timeFormat.tryParseStrict(prayer.time);
      if (time != null &&
          !DateTime(now.year, now.month, now.day, time.hour, time.minute)
              .isBefore(currentMinute)) {
        return prayer;
      }
    }
    return null;
  }

  String _formatTime(BuildContext context, PrayerTime prayer) {
    final time = _timeFormat.tryParseStrict(prayer.time);
    if (time == null) return prayer.time;
    return MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(time),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
  }

  Widget _buildNextPrayer(BuildContext context, PrayerTime prayer,
      {required bool isTomorrow}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = isTomorrow ? 'Next prayer · Tomorrow' : 'Next prayer';
    return Card(
      color: colors.primary,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: theme.textTheme.labelLarge
                      ?.copyWith(color: colors.onPrimary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    prayer.name,
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(color: colors.onPrimary),
                  ),
                  Text(
                    _formatTime(context, prayer),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: colors.onPrimary,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPrayerRow(BuildContext context, PrayerTime prayer,
      {required bool isNext}) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(prayer.name, style: theme.textTheme.titleMedium),
                  if (isNext)
                    Text(
                      'Next prayer',
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: theme.colorScheme.primary),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  _formatTime(context, prayer),
                  textAlign: TextAlign.end,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
