import 'package:flutter/material.dart';

const List<String> eventCourses = [
  'Compiler',
  'Compiler Lab',
  'Artificial Intelligence',
  'Artificial Intelligence Lab',
  'Cryptography',
  'Web Technology',
];

const List<String> eventTypes = [
  'Assignment',
  'Tutorial',
  'Presentation',
  'Viva',
  'Lab Final',
  'Lab Test',
  'Project Submission',
  'Others',
];

const Map<String, IconData> eventTypeIcons = {
  'Assignment': Icons.assignment_outlined,
  'Tutorial': Icons.menu_book_outlined,
  'Presentation': Icons.co_present_outlined,
  'Viva': Icons.record_voice_over_outlined,
  'Lab Final': Icons.science_outlined,
  'Lab Test': Icons.biotech_outlined,
  'Project Submission': Icons.upload_file_outlined,
  'Others': Icons.event_note_outlined,
};

const Map<String, Color> eventTypeColors = {
  'Assignment': Color(0xFF1976D2),
  'Tutorial': Color(0xFF388E3C), 
  'Presentation': Color(0xFF7B1FA2),
  'Viva': Color(0xFFC2185B),
  'Lab Final': Color(0xFFD32F2F), 
  'Lab Test': Color(0xFFF57C00),       
  'Project Submission': Color(0xFF0097A7),
  'Others': Color(0xFF616161),
};