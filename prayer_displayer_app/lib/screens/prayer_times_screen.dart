import 'package:flutter/material.dart';
import 'package:prayer_displayer_app/models/prayer_time.dart';
import 'package:prayer_displayer_app/services/prayer_service.dart';

/// Screen that displays today's prayer times
class PrayerTimesScreen extends StatefulWidget {
  @override
  _PrayerTimesScreenState createState() => _PrayerTimesScreenState();
}

class _PrayerTimesScreenState extends State<PrayerTimesScreen> {
  final PrayerService _prayerService = PrayerService();
  bool isLoading = true;
  String? errorMessage;
  bool usingCachedData = false;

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
      });
    } catch (e) {
      setState(() {
        isLoading = false;
        errorMessage = "Failed to load prayer times: $e";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Today\'s Prayers'),
        centerTitle: true,
        actions: [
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

    if (_prayerService.todayPrayers == null) {
      return Center(
        child: Text('No prayer times available for today.'),
      );
    }

    return SingleChildScrollView(
      physics: AlwaysScrollableScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLocationInfo(),
            SizedBox(height: 16),
            _buildPrayerTimesList(),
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
            SizedBox(height: 8),
            Text(
              'Date: ${_formatDate(_prayerService.todayPrayers!.date)}',
              style: TextStyle(fontSize: 16),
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
              _prayerService.todayPrayers!.prayers.length,
              (index) => _buildPrayerTimeItem(
                _prayerService.todayPrayers!.prayers[index],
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
        border: index < _prayerService.todayPrayers!.prayers.length - 1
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

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}
