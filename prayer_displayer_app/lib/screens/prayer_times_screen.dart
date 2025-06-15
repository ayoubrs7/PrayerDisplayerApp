import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:prayer_displayer_app/models/prayer_time.dart';
import 'package:prayer_displayer_app/services/prayer_service.dart';

/// Screen that displays prayer times for the selected day
class PrayerTimesScreen extends StatefulWidget {
  @override
  _PrayerTimesScreenState createState() => _PrayerTimesScreenState();
}

class _PrayerTimesScreenState extends State<PrayerTimesScreen> {
  final PrayerService _prayerService = PrayerService();
  bool isLoading = true;
  String? errorMessage;
  bool usingCachedData = false;
  DailyPrayers? _displayedPrayers;

  @override
  void initState() {
    super.initState();
    _loadPrayerTimes();
  }

  /// Load prayer times from API or cache
  Future<void> _loadPrayerTimes({bool forceRefresh = false}) async {
    setState(() {
      isLoading = true;
      errorMessage = null;
      usingCachedData = false;
    });

    try {
      if (forceRefresh) {
        await _prayerService.clearCache();
      }
      
      await _prayerService.getPrayerTimings();
      
      setState(() {
        isLoading = false;
        usingCachedData = forceRefresh ? false : true;
        _displayedPrayers = _prayerService.selectedDayPrayers;
      });
    } catch (e) {
      setState(() {
        isLoading = false;
        errorMessage = "Failed to load prayer times: $e";
      });
    }
  }

  /// Navigate to the next day
  Future<void> _goToNextDay() async {
    final nextDayPrayers = await _prayerService.nextDay();
    if (nextDayPrayers != null) {
      setState(() {
        _displayedPrayers = nextDayPrayers;
      });
    }
  }

  /// Navigate to the previous day
  Future<void> _goToPreviousDay() async {
    final prevDayPrayers = await _prayerService.previousDay();
    if (prevDayPrayers != null) {
      setState(() {
        _displayedPrayers = prevDayPrayers;
      });
    }
  }

  /// Go to today
  Future<void> _goToToday() async {
    final todayPrayers = await _prayerService.goToToday();
    if (todayPrayers != null) {
      setState(() {
        _displayedPrayers = todayPrayers;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_buildTitle()),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.today),
            tooltip: 'Go to Today',
            onPressed: _goToToday,
          ),
          IconButton(
            icon: Icon(Icons.refresh),
            tooltip: 'Refresh Data',
            onPressed: () => _loadPrayerTimes(forceRefresh: true),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadPrayerTimes(forceRefresh: true),
        child: _buildBody(),
      ),
    );
  }

  /// Build the title based on selected date
  String _buildTitle() {
    if (isLoading) return 'Loading Prayers...';
    
    final now = DateTime.now();
    final selectedDate = _prayerService.selectedDate;
    
    if (selectedDate.year == now.year && 
        selectedDate.month == now.month && 
        selectedDate.day == now.day) {
      return "Today's Prayers";
    }
    
    return DateFormat('MMMM d, yyyy').format(selectedDate);
  }

  Widget _buildBody() {
    if (isLoading) {
      return Center(child: CircularProgressIndicator());
    }

    if (errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: Colors.red),
            SizedBox(height: 16),
            Text(
              errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.red),
            ),
            SizedBox(height: 24),
            ElevatedButton(
              onPressed: _loadPrayerTimes,
              child: Text('Try Again'),
            ),
          ],
        ),
      );
    }

    if (_displayedPrayers == null) {
      return Center(
        child: Text('No prayer times available for the selected date.'),
      );
    }

    return SingleChildScrollView(
      physics: AlwaysScrollableScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDateNavigation(),
            SizedBox(height: 16),
            _buildLocationInfo(),
            SizedBox(height: 16),
            _buildPrayerTimesList(),
          ],
        ),
      ),
    );
  }

  Widget _buildDateNavigation() {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              icon: Icon(Icons.arrow_back_ios),
              onPressed: _prayerService.hasPreviousDay() ? _goToPreviousDay : null,
              tooltip: 'Previous Day',
            ),
            Column(
              children: [
                Text(
                  DateFormat('MMMM d, yyyy').format(_prayerService.selectedDate),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  _isToday() ? 'Today' : _getDayName(_prayerService.selectedDate),
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ),
            IconButton(
              icon: Icon(Icons.arrow_forward_ios),
              onPressed: _prayerService.hasNextDay() ? _goToNextDay : null,
              tooltip: 'Next Day',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationInfo() {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Location',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.location_on, color: Colors.blue),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_prayerService.currentCity ?? "Unknown"}, ${_prayerService.currentCountry ?? "Unknown"}',
                    style: TextStyle(fontSize: 16),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrayerTimesList() {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Prayer Times',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 16),
            ...List.generate(
              _displayedPrayers!.prayers.length,
              (index) => _buildPrayerTimeItem(
                _displayedPrayers!.prayers[index],
                index,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrayerTimeItem(PrayerTime prayer, int index) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: index < _displayedPrayers!.prayers.length - 1
            ? Border(bottom: BorderSide(color: Colors.grey.shade300))
            : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(Icons.access_time, color: _getPrayerColor(prayer.name)),
              SizedBox(width: 12),
              Text(
                prayer.name,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          Text(
            prayer.time,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: _getPrayerColor(prayer.name),
            ),
          ),
        ],
      ),
    );
  }

  Color _getPrayerColor(String prayerName) {
    switch (prayerName) {
      case 'Fajr':
        return Colors.blue;
      case 'Dhuhr':
        return Colors.orange;
      case 'Asr':
        return Colors.green;
      case 'Maghrib':
        return Colors.red;
      case 'Isha':
        return Colors.purple;
      default:
        return Colors.black;
    }
  }

  String _getDayName(DateTime date) {
    return DateFormat('EEEE').format(date); // Returns the full day name (e.g., "Monday")
  }

  bool _isToday() {
    final now = DateTime.now();
    final selected = _prayerService.selectedDate;
    return now.year == selected.year && now.month == selected.month && now.day == selected.day;
  }
}
