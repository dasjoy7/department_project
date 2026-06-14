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

  // ── University (fixed defaults) ─────────────────────────────────────────
  static const String _universityName = 'Leading University';
  static const String _departmentName =
      'Department of Computer Science & Engineering';

  // ── Student info ─────────────────────────────────────────────────────────
  final _studentNameCtrl = TextEditingController();
  final _studentIdCtrl = TextEditingController();
  final _batchCtrl = TextEditingController();
  final _sectionCtrl = TextEditingController();

  // ── Course info ──────────────────────────────────────────────────────────
  final _courseCodeCtrl = TextEditingController();
  final _courseTitleCtrl = TextEditingController();

  // ── Assignment info ──────────────────────────────────────────────────────
  final _assignmentNoCtrl = TextEditingController(text: '01');
  final _assignmentTitleCtrl = TextEditingController();
  final _submissionDateCtrl = TextEditingController(
    text: DateFormat('dd MMMM yyyy').format(DateTime.now()),
  );

  // ── Teacher info ─────────────────────────────────────────────────────────
  final _teacherNameCtrl = TextEditingController();
  final _teacherDesignationCtrl = TextEditingController();
  final _teacherFacultyCtrl = TextEditingController();

  bool _isGenerating = false;
  List<_TeacherOption> _teachers = [];

  @override
  void initState() {
    super.initState();
    _loadStudentInfo();
    _loadTeachers();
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

    _setTextIfEmpty(
      _studentNameCtrl,
      profile?['full_name'] ?? fallback['full_name'],
    );
    _setTextIfEmpty(
      _studentIdCtrl,
      profile?['student_id'] ?? fallback['student_id'],
    );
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
    } catch (_) {
      // Keep the teacher field usable even if suggestions cannot be loaded.
    }
  }

  void _selectTeacher(_TeacherOption teacher) {
    _teacherNameCtrl.text = teacher.fullName;
    _teacherDesignationCtrl.text = teacher.designation;
    _teacherFacultyCtrl.text = _departmentLabel(teacher.department);
  }

  String _departmentLabel(String department) {
    final value = department.trim();
    if (value.toUpperCase() == 'CSE') {
      return 'Computer Science & Engineering';
    }
    return value;
  }

  // ────────────────────────────────────────────────────────────────────────
  //  PDF builder
  // ────────────────────────────────────────────────────────────────────────
  Future<Uint8List> _buildPdf() async {
    final doc = pw.Document();

    // Load fonts
    final ttf = await PdfGoogleFonts.notoSerifRegular();
    final ttfBold = await PdfGoogleFonts.notoSerifBold();
    final ttfItalic = await PdfGoogleFonts.notoSerifItalic();

    // Load logo image from assets
    final logoImage = await imageFromAssetBundle(
      'lib/assets/Leading_University_Logo.png',
    );

    // A4 page size: 595 × 842 pt
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 60, vertical: 50),
        build: (pw.Context ctx) {
          // Use controller values with sensible fallbacks
          final coverPageType = _coverPageType;
          final courseTitle = _courseTitleCtrl.text.trim().isNotEmpty
              ? _courseTitleCtrl.text.trim()
              : 'Data Structure';
          final courseCode = _courseCodeCtrl.text.trim().isNotEmpty
              ? _courseCodeCtrl.text.trim()
              : 'CSE-3212';
          final assignmentTitle = _assignmentTitleCtrl.text.trim().isNotEmpty
              ? _assignmentTitleCtrl.text.trim()
              : '';
          final assignmentNo = _assignmentNoCtrl.text.trim().isNotEmpty
              ? _assignmentNoCtrl.text.trim()
              : '-';
          final teacherName = _teacherNameCtrl.text.trim().isNotEmpty
              ? _teacherNameCtrl.text.trim()
              : 'teacher name';
          final teacherDesignation =
              _teacherDesignationCtrl.text.trim().isNotEmpty
              ? _teacherDesignationCtrl.text.trim()
              : 'Adjunct Lecturer';
          final teacherFaculty = _teacherFacultyCtrl.text.trim().isNotEmpty
              ? _teacherFacultyCtrl.text.trim()
              : '-';
          final studentName = _studentNameCtrl.text.trim().isNotEmpty
              ? _studentNameCtrl.text.trim()
              : 'student name';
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
                  pw.SizedBox(
                    width: labelWidth,
                    child: pw.Text(
                      label,
                      style: pw.TextStyle(font: ttfBold, fontSize: 12),
                    ),
                  ),
                  pw.SizedBox(
                    width: 10,
                    child: pw.Text(
                      ':',
                      style: pw.TextStyle(font: ttfBold, fontSize: 12),
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Expanded(
                    child: pw.Text(
                      value,
                      style: pw.TextStyle(font: ttf, fontSize: 12),
                    ),
                  ),
                ],
              ),
            );
          }

          return pw.Center(
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.max,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Image(
                  logoImage,
                  width: 90,
                  height: 90,
                  fit: pw.BoxFit.contain,
                ),
                pw.SizedBox(height: 14),
                pw.Text(
                  _universityName,
                  style: pw.TextStyle(font: ttfBold, fontSize: 18),
                  textAlign: pw.TextAlign.center,
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  'Department of Computer Science & Engineering',
                  style: pw.TextStyle(font: ttf, fontSize: 13),
                  textAlign: pw.TextAlign.center,
                ),
                pw.SizedBox(height: 45),

                // Course Title
                infoRow('Course Title', courseTitle),
                pw.SizedBox(height: 8),
                // Course Code
                infoRow('Course Code', courseCode),
                pw.SizedBox(height: 8),

                // Assignment / Lab Report No
                infoRow('$coverPageType No', assignmentNo),
                pw.SizedBox(height: 8),

                // Assignment / Lab Report Title
                infoRow(
                  '$coverPageType Title',
                  assignmentTitle.isNotEmpty ? assignmentTitle : '-',
                ),
                pw.SizedBox(height: 50),

                // Submitted To
                pw.Text(
                  'Submitted To',
                  style: pw.TextStyle(font: ttfBold, fontSize: 13),
                ),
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

                // Submitted By (left-aligned, no box)
                pw.Text(
                  'Submitted By',
                  style: pw.TextStyle(font: ttfBold, fontSize: 13),
                ),
                pw.SizedBox(height: 10),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    infoRow('Name', studentName),
                    pw.SizedBox(height: 6),
                    infoRow('Faculty', 'Computer Science & Engineering'),
                    pw.SizedBox(height: 6),
                    infoRow('Batch', batch.isNotEmpty ? batch : '-'),
                    pw.SizedBox(height: 6),
                    infoRow('Section', section.isNotEmpty ? section : '-'),
                    pw.SizedBox(height: 6),

                    infoRow('ID', studentId.isNotEmpty ? studentId : '-'),
                  ],
                ),

                pw.Spacer(),

                // Date at bottom
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    pw.Text(
                      'Date: ',
                      style: pw.TextStyle(font: ttfBold, fontSize: 12),
                    ),
                    pw.Text(
                      _submissionDateCtrl.text,
                      style: pw.TextStyle(font: ttf, fontSize: 12),
                    ),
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

  // ────────────────────────────────────────────────────────────────────────
  //  Helpers for PDF widgets
  // ────────────────────────────────────────────────────────────────────────
  pw.Widget _hRule({double thickness = 1, bool dashed = false}) {
    if (dashed) {
      return pw.Row(
        children: List.generate(
          60,
          (_) => pw.Expanded(
            child: pw.Container(
              height: 1,
              margin: const pw.EdgeInsets.symmetric(horizontal: 2),
              color: PdfColors.blueGrey300,
            ),
          ),
        ),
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
      children: rows.map((row) {
        return pw.TableRow(
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Text(
                row[0],
                style: pw.TextStyle(font: ttfBold, fontSize: 11),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Text(':', style: pw.TextStyle(font: ttfBold)),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Text(
                row[1],
                style: pw.TextStyle(font: ttf, fontSize: 11),
              ),
            ),
          ],
        );
      }).toList(),
    );
  }

  // ────────────────────────────────────────────────────────────────────────
  //  Download / share
  // ────────────────────────────────────────────────────────────────────────
  Future<void> _downloadPdf() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isGenerating = true);
    try {
      final bytes = await _buildPdf();
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'Cover_${_courseCodeCtrl.text}_${_studentIdCtrl.text}.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error generating PDF: $e')));
      }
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
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => _PdfPreviewPage(pdfBytes: bytes)),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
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
      appBar: AppBar(
        title: Text('$_coverPageType Cover Page'),
        centerTitle: true,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            // ── University card (read-only) ────────────────────────────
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
                      ButtonSegment(
                        value: 'Assignment',
                        label: Text('Assignment'),
                        icon: Icon(Icons.assignment_outlined),
                      ),
                      ButtonSegment(
                        value: 'Lab Report',
                        label: Text('Lab Report'),
                        icon: Icon(Icons.science_outlined),
                      ),
                    ],
                    selected: {_coverPageType},
                    onSelectionChanged: (selection) {
                      setState(() => _coverPageType = selection.first);
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // ── Course info ────────────────────────────────────────────
            _SectionCard(
              icon: Icons.menu_book_outlined,
              title: 'Course Information',
              color: colorScheme.secondaryContainer,
              children: [
                _Field(
                  ctrl: _courseCodeCtrl,
                  label: 'Course Code',
                  hint: 'e.g. CSE-301',
                  validator: _required,
                ),
                _Field(
                  ctrl: _courseTitleCtrl,
                  label: 'Course Title',
                  hint: 'e.g. Data Structures',
                  validator: _required,
                ),
              ],
            ),

            const SizedBox(height: 12),

            // ── Assignment info ────────────────────────────────────────
            _SectionCard(
              icon: Icons.assignment_outlined,
              title: '$_coverPageType Details',
              color: colorScheme.tertiaryContainer,
              children: [
                _Field(
                  ctrl: _assignmentNoCtrl,
                  label: '$_coverPageType No.',
                  hint: '01',
                  validator: _required,
                ),
                _Field(
                  ctrl: _assignmentTitleCtrl,
                  label: '$_coverPageType Topic / Title',
                  hint: 'Optional topic description',
                  maxLines: 2,
                ),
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
                      _submissionDateCtrl.text = DateFormat(
                        'dd MMMM yyyy',
                      ).format(picked);
                    }
                  },
                ),
              ],
            ),

            const SizedBox(height: 12),

            // ── Teacher info ───────────────────────────────────────────
            _SectionCard(
              icon: Icons.person_outline,
              title: 'Teacher (Submitted To)',
              color: colorScheme.primaryContainer,
              children: [
                _TeacherAutocompleteField(
                  ctrl: _teacherNameCtrl,
                  label: 'Teacher Name',
                  hint: 'e.g. Md. Rahat Hossain',
                  validator: _required,
                  teachers: _teachers,
                  onSelected: _selectTeacher,
                ),
                _Field(
                  ctrl: _teacherDesignationCtrl,
                  label: 'Designation',
                  hint: 'e.g. Lecturer, CSE',
                ),
                _Field(
                  ctrl: _teacherFacultyCtrl,
                  label: 'Faculty',
                  hint: 'e.g. Computer Science & Engineering',
                  validator: _required,
                ),
              ],
            ),

            const SizedBox(height: 12),

            // ── Student info ───────────────────────────────────────────
            _SectionCard(
              icon: Icons.badge_outlined,
              title: 'Student (Submitted By)',
              color: colorScheme.secondaryContainer,
              children: [
                _Field(
                  ctrl: _studentNameCtrl,
                  label: 'Your Full Name',
                  hint: 'e.g. Arif Hossain',
                  validator: _required,
                ),
                _Field(
                  ctrl: _studentIdCtrl,
                  label: 'Student ID',
                  hint: 'e.g. 01-230101101',
                  validator: _required,
                ),
                _Field(
                  ctrl: _batchCtrl,
                  label: 'Batch',
                  hint: 'e.g. 61',
                  validator: _required,
                ),
                _Field(
                  ctrl: _sectionCtrl,
                  label: 'Section',
                  hint: 'e.g. C',
                  validator: _required,
                ),
              ],
            ),
          ],
        ),
      ),

      // ── FAB-style bottom bar ─────────────────────────────────────────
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
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _isGenerating ? null : _downloadPdf,
                  icon: _isGenerating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.download_rounded),
                  label: Text(_isGenerating ? 'Generating…' : 'Download PDF'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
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
          IconButton(
            icon: const Icon(Icons.print),
            tooltip: 'Print',
            onPressed: () => Printing.layoutPdf(
              onLayout: (format) async => pdfBytes,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'Share',
            onPressed: () => Printing.sharePdf(
              bytes: pdfBytes,
              filename: 'cover_page.pdf',
            ),
          ),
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

// ── Reusable widgets ─────────────────────────────────────────────────────
class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.color,
    required this.children,
  });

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
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, size: 18),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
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
  const _Field({
    required this.ctrl,
    required this.label,
    this.hint,
    this.validator,
    this.maxLines = 1,
    this.readOnly = false,
    this.onTap,
  });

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
          suffixIcon: readOnly
              ? const Icon(Icons.calendar_today_outlined, size: 18)
              : null,
        ),
      ),
    );
  }
}

class _TeacherAutocompleteField extends StatelessWidget {
  const _TeacherAutocompleteField({
    required this.ctrl,
    required this.label,
    required this.teachers,
    required this.onSelected,
    this.hint,
    this.validator,
  });

  final TextEditingController ctrl;
  final String label;
  final String? hint;
  final String? Function(String?)? validator;
  final List<_TeacherOption> teachers;
  final ValueChanged<_TeacherOption> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Autocomplete<_TeacherOption>(
        displayStringForOption: (teacher) => teacher.fullName,
        optionsBuilder: (textEditingValue) {
          final query = textEditingValue.text.trim().toLowerCase();
          if (query.isEmpty) return const Iterable<_TeacherOption>.empty();
          return teachers.where((teacher) {
            return teacher.fullName.toLowerCase().contains(query) ||
                teacher.acronym.toLowerCase().contains(query);
          }).take(8);
        },
        onSelected: onSelected,
        fieldViewBuilder:
            (context, textEditingController, focusNode, onFieldSubmitted) {
              if (textEditingController.text != ctrl.text) {
                textEditingController.value = ctrl.value;
              }
              textEditingController.addListener(() {
                if (ctrl.text != textEditingController.text) {
                  ctrl.value = textEditingController.value;
                }
              });

              return TextFormField(
                controller: textEditingController,
                focusNode: focusNode,
                validator: validator,
                decoration: InputDecoration(
                  labelText: label,
                  hintText: hint,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              );
            },
        optionsViewBuilder: (context, onSelected, options) {
          return Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(10),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  itemCount: options.length,
                  itemBuilder: (context, index) {
                    final teacher = options.elementAt(index);
                    return ListTile(
                      dense: true,
                      title: Text(teacher.fullName),
                      subtitle: Text(
                        [
                          teacher.acronym,
                          if (teacher.designation.isNotEmpty)
                            teacher.designation,
                        ].join(' - '),
                      ),
                      onTap: () => onSelected(teacher),
                    );
                  },
                ),
              ),
            ),
          );
        },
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
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ),
          const Text(
            ': ',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TeacherOption {
  const _TeacherOption({
    required this.acronym,
    required this.fullName,
    required this.department,
    required this.designation,
  });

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
