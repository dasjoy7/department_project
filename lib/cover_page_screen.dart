import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CoverPageScreen extends StatefulWidget {
  const CoverPageScreen({super.key});

  @override
  State<CoverPageScreen> createState() => _CoverPageScreenState();
}

class _CoverPageScreenState extends State<CoverPageScreen> {
  final _formKey = GlobalKey<FormState>();
  String _coverPageType = 'Assignment';

  static const String _universityName = 'Leading University';
  static const String _departmentName =
      'Department of Computer Science & Engineering';

  final _studentNameCtrl = TextEditingController();
  final _studentIdCtrl = TextEditingController();
  final _batchCtrl = TextEditingController();
  final _sectionCtrl = TextEditingController();

  final _courseCodeCtrl = TextEditingController();
  final _courseTitleCtrl = TextEditingController();

  final _assignmentNoCtrl = TextEditingController(text: '01');
  final _assignmentTitleCtrl = TextEditingController();
  final _submissionDateCtrl = TextEditingController(
    text: DateFormat('dd MMMM yyyy').format(DateTime.now()),
  );

  final _teacherNameCtrl = TextEditingController();
  final _teacherDesignationCtrl = TextEditingController();
  final _teacherFacultyCtrl = TextEditingController();

  bool _isGenerating = false;
  List<_TeacherOption> _teachers = [];
  List<_CourseOption> _courses = [];  // ← NEW

  @override
  void initState() {
    super.initState();
    _loadStudentInfo();
    _loadTeachers();
    _loadCourses();  // ← NEW
    if (_teacherFacultyCtrl.text.trim().isEmpty) {
      _teacherFacultyCtrl.text = 'Computer Science & Engineering';
    }
  }

  @override
  void dispose() {
    for (final c in [
      _studentNameCtrl,
      _studentIdCtrl,
      _batchCtrl,
      _sectionCtrl,
      _courseCodeCtrl,
      _courseTitleCtrl,
      _assignmentNoCtrl,
      _assignmentTitleCtrl,
      _submissionDateCtrl,
      _teacherNameCtrl,
      _teacherDesignationCtrl,
      _teacherFacultyCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadStudentInfo() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    final metadata = user.userMetadata ?? {};
    final fallback = {
      'full_name': metadata['full_name'] ?? metadata['name'],
      'student_id': metadata['student_id'],
      'batch': metadata['batch'],
      'section': metadata['section'],
    };

    Map<String, dynamic>? profile;
    try {
      profile = await supabase
          .from('profiles')
          .select('full_name, student_id, batch, section')
          .eq('id', user.id)
          .maybeSingle();
    } catch (_) {
      profile = null;
    }

    if (!mounted) return;

    _setTextIfEmpty(_studentNameCtrl, profile?['full_name'] ?? fallback['full_name']);
    _setTextIfEmpty(_studentIdCtrl, profile?['student_id'] ?? fallback['student_id']);
    _setTextIfEmpty(_batchCtrl, profile?['batch'] ?? fallback['batch']);
    _setTextIfEmpty(_sectionCtrl, profile?['section'] ?? fallback['section']);
  }

  void _setTextIfEmpty(TextEditingController controller, Object? value) {
    final text = value?.toString().trim();
    if (controller.text.trim().isEmpty && text != null && text.isNotEmpty) {
      controller.text = text;
    }
  }

  Future<void> _loadTeachers() async {
    try {
      final data = await Supabase.instance.client
          .from('teachers')
          .select('acronym, full_name, department, designation')
          .order('full_name', ascending: true);
      if (!mounted) return;
      setState(() {
        _teachers = List<Map<String, dynamic>>.from(data)
            .map(_TeacherOption.fromJson)
            .toList();
      });
    } catch (e) {
      print('Teacher load error: $e');
    }
  }

  // ── NEW: load courses ────────────────────────────────────────────────────
  Future<void> _loadCourses() async {
    try {
      final data = await Supabase.instance.client
          .from('courses')
          .select('course_code, course_name')
          .order('course_name', ascending: true);
      if (!mounted) return;
      setState(() {
        _courses = List<Map<String, dynamic>>.from(data)
            .map(_CourseOption.fromJson)
            .toList();
      });
    } catch (e) {
      print('Course load error: $e');
    }
  }

  void _selectTeacher(_TeacherOption teacher) {
    _teacherNameCtrl.text = teacher.fullName;
    _teacherDesignationCtrl.text = teacher.designation;
    _teacherFacultyCtrl.text = _departmentLabel(teacher.department);
  }

  // ── NEW: select course ───────────────────────────────────────────────────
  void _selectCourse(_CourseOption course) {
    _courseTitleCtrl.text = course.courseName;
    _courseCodeCtrl.text = course.courseCode;
  }

  String _departmentLabel(String department) {
    final value = department.trim();
    if (value.toUpperCase() == 'CSE') return 'Computer Science & Engineering';
    return value;
  }

  // ────────────────────────────────────────────────────────────────────────
  //  PDF builder — unchanged
  // ────────────────────────────────────────────────────────────────────────
  Future<Uint8List> _buildPdf() async {
    final doc = pw.Document();
    final ttf = await PdfGoogleFonts.notoSerifRegular();
    final ttfBold = await PdfGoogleFonts.notoSerifBold();
    final ttfItalic = await PdfGoogleFonts.notoSerifItalic();
    final logoImage = await imageFromAssetBundle('lib/assets/Leading_University_Logo.png');

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 60, vertical: 50),
        build: (pw.Context ctx) {
          final coverPageType = _coverPageType;
          final courseTitle = _courseTitleCtrl.text.trim().isNotEmpty ? _courseTitleCtrl.text.trim() : 'Data Structure';
          final courseCode = _courseCodeCtrl.text.trim().isNotEmpty ? _courseCodeCtrl.text.trim() : 'CSE-3212';
          final assignmentTitle = _assignmentTitleCtrl.text.trim().isNotEmpty ? _assignmentTitleCtrl.text.trim() : '';
          final assignmentNo = _assignmentNoCtrl.text.trim().isNotEmpty ? _assignmentNoCtrl.text.trim() : '-';
          final teacherName = _teacherNameCtrl.text.trim().isNotEmpty ? _teacherNameCtrl.text.trim() : 'teacher name';
          final teacherDesignation = _teacherDesignationCtrl.text.trim().isNotEmpty ? _teacherDesignationCtrl.text.trim() : 'Adjunct Lecturer';
          final teacherFaculty = _teacherFacultyCtrl.text.trim().isNotEmpty ? _teacherFacultyCtrl.text.trim() : '-';
          final studentName = _studentNameCtrl.text.trim().isNotEmpty ? _studentNameCtrl.text.trim() : 'student name';
          final studentId = _studentIdCtrl.text.trim();
          final batch = _batchCtrl.text.trim();
          final section = _sectionCtrl.text.trim();
          const infoLeftPadding = 36.0;
          const labelWidth = 105.0;

          pw.Widget infoRow(String label, String value) {
            return pw.Padding(
              padding: const pw.EdgeInsets.only(left: infoLeftPadding),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(width: labelWidth, child: pw.Text(label, style: pw.TextStyle(font: ttfBold, fontSize: 12))),
                  pw.SizedBox(width: 10, child: pw.Text(':', style: pw.TextStyle(font: ttfBold, fontSize: 12))),
                  pw.SizedBox(width: 8),
                  pw.Expanded(child: pw.Text(value, style: pw.TextStyle(font: ttf, fontSize: 12))),
                ],
              ),
            );
          }

          return pw.Center(
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.max,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Image(logoImage, width: 90, height: 90, fit: pw.BoxFit.contain),
                pw.SizedBox(height: 14),
                pw.Text(_universityName, style: pw.TextStyle(font: ttfBold, fontSize: 18), textAlign: pw.TextAlign.center),
                pw.SizedBox(height: 6),
                pw.Text('Department of Computer Science & Engineering', style: pw.TextStyle(font: ttf, fontSize: 13), textAlign: pw.TextAlign.center),
                pw.SizedBox(height: 45),
                infoRow('Course Title', courseTitle),
                pw.SizedBox(height: 8),
                infoRow('Course Code', courseCode),
                pw.SizedBox(height: 8),
                infoRow('$coverPageType No', assignmentNo),
                pw.SizedBox(height: 8),
                infoRow('$coverPageType Title', assignmentTitle.isNotEmpty ? assignmentTitle : '-'),
                pw.SizedBox(height: 50),
                pw.Text('Submitted To', style: pw.TextStyle(font: ttfBold, fontSize: 13)),
                pw.SizedBox(height: 10),
                pw.Container(
                  alignment: pw.Alignment.centerLeft,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      infoRow('Name', teacherName),
                      pw.SizedBox(height: 6),
                      infoRow('Designation', teacherDesignation),
                      pw.SizedBox(height: 6),
                      infoRow('Faculty', teacherFaculty),
                    ],
                  ),
                ),
                pw.SizedBox(height: 50),
                pw.Text('Submitted By', style: pw.TextStyle(font: ttfBold, fontSize: 13)),
                pw.SizedBox(height: 10),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    infoRow('Name', studentName),
                    pw.SizedBox(height: 6),
                    infoRow('Department', 'Computer Science & Engineering'),
                    pw.SizedBox(height: 6),
                    infoRow('Batch', batch.isNotEmpty ? batch : '-'),
                    pw.SizedBox(height: 6),
                    infoRow('Section', section.isNotEmpty ? section : '-'),
                    pw.SizedBox(height: 6),
                    infoRow('ID', studentId.isNotEmpty ? studentId : '-'),
                  ],
                ),
                pw.Spacer(),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    pw.Text('Date: ', style: pw.TextStyle(font: ttfBold, fontSize: 12)),
                    pw.Text(_submissionDateCtrl.text, style: pw.TextStyle(font: ttf, fontSize: 12)),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );

    return doc.save();
  }

  pw.Widget _hRule({double thickness = 1, bool dashed = false}) {
    if (dashed) {
      return pw.Row(
        children: List.generate(60, (_) => pw.Expanded(
          child: pw.Container(height: 1, margin: const pw.EdgeInsets.symmetric(horizontal: 2), color: PdfColors.blueGrey300),
        )),
      );
    }
    return pw.Container(height: thickness, color: PdfColors.blueGrey800);
  }

  pw.Widget _infoTable(pw.Font ttf, pw.Font ttfBold, List<List<String>> rows) {
    return pw.Table(
      columnWidths: {
        0: const pw.FlexColumnWidth(1.8),
        1: const pw.FlexColumnWidth(0.1),
        2: const pw.FlexColumnWidth(3),
      },
      children: rows.map((row) => pw.TableRow(children: [
        pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 3), child: pw.Text(row[0], style: pw.TextStyle(font: ttfBold, fontSize: 11))),
        pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 3), child: pw.Text(':', style: pw.TextStyle(font: ttfBold))),
        pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 3), child: pw.Text(row[1], style: pw.TextStyle(font: ttf, fontSize: 11))),
      ])).toList(),
    );
  }

  Future<void> _downloadPdf() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isGenerating = true);
    try {
      final bytes = await _buildPdf();
      await Printing.sharePdf(bytes: bytes, filename: 'Cover_${_courseCodeCtrl.text}_${_studentIdCtrl.text}.pdf');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error generating PDF: $e')));
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _previewPdf() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isGenerating = true);
    try {
      final bytes = await _buildPdf();
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => _PdfPreviewPage(pdfBytes: bytes)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  // ────────────────────────────────────────────────────────────────────────
  //  UI
  // ────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text('$_coverPageType Cover Page'), centerTitle: true),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            _SectionCard(
              icon: Icons.school_outlined,
              title: 'University (Default)',
              color: colorScheme.primaryContainer,
              children: [
                _ReadOnlyTile(label: 'University', value: _universityName),
                _ReadOnlyTile(label: 'Department', value: _departmentName),
              ],
            ),

            const SizedBox(height: 22),

            _SectionCard(
              icon: Icons.description_outlined,
              title: 'Cover Page Type',
              color: colorScheme.tertiaryContainer,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Assignment', label: Text('Assignment'), icon: Icon(Icons.assignment_outlined)),
                      ButtonSegment(value: 'Lab Report', label: Text('Lab Report'), icon: Icon(Icons.science_outlined)),
                    ],
                    selected: {_coverPageType},
                    onSelectionChanged: (selection) => setState(() => _coverPageType = selection.first),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // ── Course info ── NOW with search ─────────────────────────
            _SectionCard(
              icon: Icons.menu_book_outlined,
              title: 'Course Information',
              color: colorScheme.secondaryContainer,
              children: [
                // ── Course search field ────────────────────────────────
                _CourseSearchField(
                  courses: _courses,
                  onSelected: _selectCourse,
                ),
                // ── Course title (auto-filled, still editable) ─────────
                _CourseNameField(
                  ctrl: _courseTitleCtrl,
                  courses: _courses,
                  onSelected: _selectCourse,
                  validator: _required,
                ),
                // ── Course code (auto-filled, still editable) ──────────
                _Field(
                  ctrl: _courseCodeCtrl,
                  label: 'Course Code',
                  hint: 'e.g. CSE-301',
                  validator: _required,
                ),
              ],
            ),

            const SizedBox(height: 12),

            _SectionCard(
              icon: Icons.assignment_outlined,
              title: '$_coverPageType Details',
              color: colorScheme.tertiaryContainer,
              children: [
                _Field(ctrl: _assignmentNoCtrl, label: '$_coverPageType No.', hint: '01', validator: _required),
                _Field(ctrl: _assignmentTitleCtrl, label: '$_coverPageType Topic / Title', hint: 'Optional topic description', maxLines: 2),
                _Field(
                  ctrl: _submissionDateCtrl,
                  label: 'Submission Date',
                  hint: 'dd MMMM yyyy',
                  validator: _required,
                  readOnly: true,
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      _submissionDateCtrl.text = DateFormat('dd MMMM yyyy').format(picked);
                    }
                  },
                ),
              ],
            ),

            const SizedBox(height: 12),

            _SectionCard(
              icon: Icons.person_outline,
              title: 'Teacher (Submitted To)',
              color: colorScheme.primaryContainer,
              children: [
                _TeacherAcronymSearchField(teachers: _teachers, onSelected: _selectTeacher),
                _TeacherNameField(ctrl: _teacherNameCtrl, teachers: _teachers, onSelected: _selectTeacher, validator: _required),
                _Field(ctrl: _teacherDesignationCtrl, label: 'Designation', hint: 'e.g. Lecturer, CSE'),
                _Field(ctrl: _teacherFacultyCtrl, label: 'Faculty', hint: 'e.g. Computer Science & Engineering', validator: _required),
              ],
            ),

            const SizedBox(height: 12),

            _SectionCard(
              icon: Icons.badge_outlined,
              title: 'Student (Submitted By)',
              color: colorScheme.secondaryContainer,
              children: [
                _Field(ctrl: _studentNameCtrl, label: 'Your Full Name', hint: 'e.g. Arif Hossain', validator: _required),
                _Field(ctrl: _studentIdCtrl, label: 'Student ID', hint: 'e.g. 01-230101101', validator: _required),
                _Field(ctrl: _batchCtrl, label: 'Batch', hint: 'e.g. 61', validator: _required),
                _Field(ctrl: _sectionCtrl, label: 'Section', hint: 'e.g. C', validator: _required),
              ],
            ),
          ],
        ),
      ),

      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isGenerating ? null : _previewPdf,
                  icon: const Icon(Icons.preview_outlined),
                  label: const Text('Preview'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _isGenerating ? null : _downloadPdf,
                  icon: _isGenerating
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.download_rounded),
                  label: Text(_isGenerating ? 'Generating…' : 'Download PDF'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'This field is required' : null;
}

// ── PDF Preview Page ──────────────────────────────────────────────────────
class _PdfPreviewPage extends StatelessWidget {
  const _PdfPreviewPage({required this.pdfBytes});
  final Uint8List pdfBytes;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cover Page Preview'),
        actions: [
          IconButton(icon: const Icon(Icons.print), tooltip: 'Print', onPressed: () => Printing.layoutPdf(onLayout: (format) async => pdfBytes)),
          IconButton(icon: const Icon(Icons.share), tooltip: 'Share', onPressed: () => Printing.sharePdf(bytes: pdfBytes, filename: 'cover_page.pdf')),
        ],
      ),
      body: PdfPreview(
        build: (_) async => pdfBytes,
        allowPrinting: true,
        allowSharing: true,
        actions: const [],
        canChangePageFormat: false,
        canChangeOrientation: false,
        initialPageFormat: PdfPageFormat.a4,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  COURSE MODEL
// ═══════════════════════════════════════════════════════════════════════════
class _CourseOption {
  const _CourseOption({required this.courseCode, required this.courseName});

  final String courseCode;
  final String courseName;

  factory _CourseOption.fromJson(Map<String, dynamic> json) {
    return _CourseOption(
      courseCode: (json['course_code'] ?? '').toString(),
      courseName: (json['course_name'] ?? '').toString(),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  COURSE SEARCH FIELD  (search by code, e.g. "CSE-301")
// ═══════════════════════════════════════════════════════════════════════════
class _CourseSearchField extends StatefulWidget {
  const _CourseSearchField({required this.courses, required this.onSelected});

  final List<_CourseOption> courses;
  final ValueChanged<_CourseOption> onSelected;

  @override
  State<_CourseSearchField> createState() => _CourseSearchFieldState();
}

class _CourseSearchFieldState extends State<_CourseSearchField> {
  final _ctrl = TextEditingController();
  List<_CourseOption> _matches = [];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    final query = value.trim().toUpperCase();
    setState(() {
      _matches = query.isEmpty
          ? []
          : widget.courses
                .where((c) => c.courseCode.toUpperCase().contains(query) ||
                              c.courseName.toUpperCase().contains(query))
                .take(6)
                .toList();
    });
  }

  void _pick(_CourseOption course) {
    widget.onSelected(course);
    _ctrl.clear();
    setState(() => _matches = []);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _ctrl,
            onChanged: _onChanged,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Search Course',
              hintText: 'e.g. CSE-301 or Data Structures …',
              isDense: true,
              prefixIcon: const Icon(Icons.search_outlined, size: 18),
              suffixIcon: _ctrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _ctrl.clear();
                        setState(() => _matches = []);
                      },
                    )
                  : null,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          if (_matches.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _matches.map((c) {
                return ActionChip(
                  avatar: CircleAvatar(
                    backgroundColor: colorScheme.secondary,
                    child: Text(
                      // Show first 2 chars of code as avatar label
                      c.courseCode.length > 2 ? c.courseCode.substring(0, 2) : c.courseCode,
                      style: TextStyle(fontSize: 10, color: colorScheme.onSecondary, fontWeight: FontWeight.bold),
                    ),
                  ),
                  label: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(c.courseCode, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      Text(c.courseName, style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                  onPressed: () => _pick(c),
                  tooltip: c.courseCode,
                );
              }).toList(),
            ),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  COURSE NAME FIELD  (typed search with overlay dropdown)
// ═══════════════════════════════════════════════════════════════════════════
class _CourseNameField extends StatefulWidget {
  const _CourseNameField({
    required this.ctrl,
    required this.courses,
    required this.onSelected,
    this.validator,
  });

  final TextEditingController ctrl;
  final List<_CourseOption> courses;
  final ValueChanged<_CourseOption> onSelected;
  final String? Function(String?)? validator;

  @override
  State<_CourseNameField> createState() => _CourseNameFieldState();
}

class _CourseNameFieldState extends State<_CourseNameField> {
  final _focusNode = FocusNode();
  OverlayEntry? _overlay;
  final _layerLink = LayerLink();
  List<_CourseOption> _matches = [];

  @override
  void initState() {
    super.initState();
    widget.ctrl.addListener(_onTextChanged);
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _removeOverlay();
    });
  }

  @override
  void dispose() {
    widget.ctrl.removeListener(_onTextChanged);
    _focusNode.dispose();
    _removeOverlay();
    super.dispose();
  }

  void _onTextChanged() {
    final query = widget.ctrl.text.trim().toLowerCase();
    if (query.isEmpty) {
      _removeOverlay();
      return;
    }
    _matches = widget.courses
        .where((c) =>
            c.courseName.toLowerCase().contains(query) ||
            c.courseCode.toLowerCase().contains(query))
        .take(8)
        .toList();

    _matches.isEmpty ? _removeOverlay() : _showOverlay();
  }

  void _showOverlay() {
    _removeOverlay();
    final overlay = Overlay.of(context);
    _overlay = OverlayEntry(
      builder: (_) => Positioned(
        width: 320,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 52),
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: _matches.length,
                itemBuilder: (context, index) {
                  final course = _matches[index];
                  return ListTile(
                    dense: true,
                    leading: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        course.courseCode,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                    title: Text(course.courseName),
                    subtitle: Text(course.courseCode),
                    onTap: () {
                      widget.onSelected(course);
                      _removeOverlay();
                      _focusNode.unfocus();
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_overlay!);
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay = null;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CompositedTransformTarget(
        link: _layerLink,
        child: TextFormField(
          controller: widget.ctrl,
          focusNode: _focusNode,
          validator: widget.validator,
          decoration: InputDecoration(
            labelText: 'Course Title',
            hintText: 'e.g. Data Structures',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  SHARED WIDGETS
// ═══════════════════════════════════════════════════════════════════════════
class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.icon, required this.title, required this.color, required this.children});

  final IconData icon;
  final String title;
  final Color color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: color.withOpacity(0.6),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: Row(
              children: [
                Icon(icon, size: 18),
                const SizedBox(width: 8),
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.ctrl, required this.label, this.hint, this.validator, this.maxLines = 1, this.readOnly = false, this.onTap});

  final TextEditingController ctrl;
  final String label;
  final String? hint;
  final String? Function(String?)? validator;
  final int maxLines;
  final bool readOnly;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        controller: ctrl,
        readOnly: readOnly,
        onTap: onTap,
        maxLines: maxLines,
        validator: validator,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          suffixIcon: readOnly ? const Icon(Icons.calendar_today_outlined, size: 18) : null,
        ),
      ),
    );
  }
}

class _TeacherAcronymSearchField extends StatefulWidget {
  const _TeacherAcronymSearchField({required this.teachers, required this.onSelected});

  final List<_TeacherOption> teachers;
  final ValueChanged<_TeacherOption> onSelected;

  @override
  State<_TeacherAcronymSearchField> createState() => _TeacherAcronymSearchFieldState();
}

class _TeacherAcronymSearchFieldState extends State<_TeacherAcronymSearchField> {
  final _ctrl = TextEditingController();
  List<_TeacherOption> _matches = [];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    final query = value.trim().toUpperCase();
    setState(() {
      _matches = query.isEmpty
          ? []
          : widget.teachers.where((t) => t.acronym.toUpperCase().startsWith(query)).take(6).toList();
    });
  }

  void _pick(_TeacherOption teacher) {
    widget.onSelected(teacher);
    _ctrl.clear();
    setState(() => _matches = []);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _ctrl,
            onChanged: _onChanged,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Search by Acronym',
              hintText: 'e.g. MRH, SKA …',
              isDense: true,
              prefixIcon: const Icon(Icons.badge_outlined, size: 18),
              suffixIcon: _ctrl.text.isNotEmpty
                  ? IconButton(icon: const Icon(Icons.clear, size: 18), onPressed: () { _ctrl.clear(); setState(() => _matches = []); })
                  : null,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          if (_matches.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _matches.map((t) {
                return ActionChip(
                  avatar: CircleAvatar(
                    backgroundColor: colorScheme.primary,
                    child: Text(
                      t.acronym.length > 2 ? t.acronym.substring(0, 2) : t.acronym,
                      style: TextStyle(fontSize: 10, color: colorScheme.onPrimary, fontWeight: FontWeight.bold),
                    ),
                  ),
                  label: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(t.acronym, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      Text(t.fullName, style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                  onPressed: () => _pick(t),
                  tooltip: '${t.designation} · ${t.department}',
                );
              }).toList(),
            ),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}

class _TeacherNameField extends StatefulWidget {
  const _TeacherNameField({required this.ctrl, required this.teachers, required this.onSelected, this.validator});

  final TextEditingController ctrl;
  final List<_TeacherOption> teachers;
  final ValueChanged<_TeacherOption> onSelected;
  final String? Function(String?)? validator;

  @override
  State<_TeacherNameField> createState() => _TeacherNameFieldState();
}

class _TeacherNameFieldState extends State<_TeacherNameField> {
  final _focusNode = FocusNode();
  OverlayEntry? _overlay;
  final _layerLink = LayerLink();
  List<_TeacherOption> _matches = [];

  @override
  void initState() {
    super.initState();
    widget.ctrl.addListener(_onTextChanged);
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _removeOverlay();
    });
  }

  @override
  void dispose() {
    widget.ctrl.removeListener(_onTextChanged);
    _focusNode.dispose();
    _removeOverlay();
    super.dispose();
  }

  void _onTextChanged() {
    final query = widget.ctrl.text.trim().toLowerCase();
    if (query.isEmpty) { _removeOverlay(); return; }
    _matches = widget.teachers
        .where((t) => t.fullName.toLowerCase().contains(query) || t.acronym.toLowerCase().contains(query))
        .take(8)
        .toList();
    _matches.isEmpty ? _removeOverlay() : _showOverlay();
  }

  void _showOverlay() {
    _removeOverlay();
    final overlay = Overlay.of(context);
    _overlay = OverlayEntry(
      builder: (_) => Positioned(
        width: 320,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 52),
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: _matches.length,
                itemBuilder: (context, index) {
                  final teacher = _matches[index];
                  return ListTile(
                    dense: true,
                    leading: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        teacher.acronym,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onPrimaryContainer),
                      ),
                    ),
                    title: Text(teacher.fullName),
                    subtitle: Text(teacher.designation),
                    onTap: () {
                      widget.onSelected(teacher);
                      _removeOverlay();
                      _focusNode.unfocus();
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_overlay!);
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay = null;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CompositedTransformTarget(
        link: _layerLink,
        child: TextFormField(
          controller: widget.ctrl,
          focusNode: _focusNode,
          validator: widget.validator,
          decoration: InputDecoration(
            labelText: 'Teacher Name',
            hintText: 'e.g. Md. Rahat Hossain',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),
    );
  }
}

class _ReadOnlyTile extends StatelessWidget {
  const _ReadOnlyTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 90, child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500))),
          const Text(': ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
          Expanded(
            child: Text(value, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7))),
          ),
        ],
      ),
    );
  }
}

class _TeacherOption {
  const _TeacherOption({required this.acronym, required this.fullName, required this.department, required this.designation});

  final String acronym;
  final String fullName;
  final String department;
  final String designation;

  factory _TeacherOption.fromJson(Map<String, dynamic> json) {
    return _TeacherOption(
      acronym: (json['acronym'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      department: (json['department'] ?? '').toString(),
      designation: (json['designation'] ?? '').toString(),
    );
  }
}