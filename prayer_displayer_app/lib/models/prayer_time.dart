class PrayerTime {
  final String name;
  final String time;

  PrayerTime({required this.name, required this.time});
}

class DailyPrayers {
  final DateTime date;
  final List<PrayerTime> prayers;

  DailyPrayers({required this.date, required this.prayers});
  
  static List<String> getPrayerNames() {
    return ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];
  }
  
  /// Get today's prayers from the raw data
  static DailyPrayers? getToday(List<Map<String, dynamic>> rawData) {
    if (rawData.isEmpty) return null;
    
    final today = DateTime.now();
    return getForDate(rawData, today);
  }
  
  /// Get prayers for a specific date
  static DailyPrayers? getForDate(List<Map<String, dynamic>> rawData, DateTime date) {
    if (rawData.isEmpty) return null;
    
    final dayStr = date.day.toString().padLeft(2, '0');
    final monthStr = date.month.toString().padLeft(2, '0');
    final yearStr = date.year.toString();
    
    // Find today's data
    for (var day in rawData) {
      final dateData = day['date']['gregorian'];
      if (dateData['day'] == dayStr && 
          dateData['month']['number'].toString().padLeft(2, '0') == monthStr && 
          dateData['year'] == yearStr) {
        
        // Extract prayer times
        final timings = day['timings'];
        List<PrayerTime> prayers = [];
        
        for (var name in getPrayerNames()) {
          if (timings.containsKey(name)) {
            String time = timings[name].split(' ')[0]; // Remove "(GMT+X)" part
            prayers.add(PrayerTime(name: name, time: time));
          }
        }
        
        return DailyPrayers(date: date, prayers: prayers);
      }
    }
    
    return null;
  }
}
