class ClassEntry {
  final String time;
  final String courseCode;
  final String courseName;
  final String teacher;
  final String room;

  const ClassEntry({
    required this.time,
    required this.courseCode,
    required this.courseName,
    required this.teacher,
    required this.room,
  });
}

class BusEntry {
  final String time;
  final String route;
  final String busNumber;

  const BusEntry({
    required this.time,
    required this.route,
    required this.busNumber,
  });
}

class DayRoutine {
  final String day;
  final List<ClassEntry> classes;

  const DayRoutine({required this.day, required this.classes});
}

class DayBusRoutine {
  final String day;
  final List<BusEntry> startingBuses;
  final List<BusEntry> returningBuses;

  const DayBusRoutine({
    required this.day,
    required this.startingBuses,
    required this.returningBuses,
  });
}