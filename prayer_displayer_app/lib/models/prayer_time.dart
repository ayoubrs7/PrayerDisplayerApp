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
    final dayStr = today.day.toString().padLeft(2, '0');
    final monthStr = today.month.toString().padLeft(2, '0');
    final yearStr = today.year.toString();
    
    // Find today's data
    for (var day in rawData) {
      final date = day['date']['gregorian'];
      if (date['day'] == dayStr && 
          date['month']['number'].toString().padLeft(2, '0') == monthStr && 
          date['year'] == yearStr) {
        
        // Extract prayer times
        final timings = day['timings'];
        List<PrayerTime> prayers = [];
        
        for (var name in getPrayerNames()) {
          if (timings.containsKey(name)) {
            String time = timings[name].split(' ')[0]; // Remove "(GMT+X)" part
            prayers.add(PrayerTime(name: name, time: time));
          }
        }
        
        return DailyPrayers(date: today, prayers: prayers);
      }
    }
    
    return null;
  }
}
