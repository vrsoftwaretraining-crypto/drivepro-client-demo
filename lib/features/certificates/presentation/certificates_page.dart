// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/models/student.dart';
import '../../../core/config/provider_config.dart';
import '../../../core/network/drivepro_api.dart';
import '../../students/providers/student_providers.dart';
import '../../../core/widgets/details_dialog.dart';

class CertificatesPage extends ConsumerWidget {
  const CertificatesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final studentsAsync = ref.watch(studentsProvider);

    return Scaffold(
      body: studentsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Unable to load students: $error')),
        data: (students) {
          final activeStudents =
              students.where((student) => student.active).toList();

          if (activeStudents.isEmpty) {
            return const Center(
              child: Text('No active students available for certificates.'),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Student certificates',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Generate a printable course completion certificate for an active student. Verify course completion before issuing.',
              ),
              const SizedBox(height: 16),
              if (ProviderConfig.hasApi) ...[
                Text(
                  'Issued certificate history',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: DriveProApi.instance.list('certificates'),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const LinearProgressIndicator();
                    }

                    if (snapshot.hasError) {
                      return Text(
                        'Certificate history unavailable: ${snapshot.error}',
                      );
                    }

                    final rows =
                        snapshot.data ?? const <Map<String, dynamic>>[];

                    if (rows.isEmpty) {
                      return const Text(
                        'No certificates have been issued yet.',
                      );
                    }

                    return Column(
                      children: rows.map((row) {
                        final data = row['data'] is Map
                            ? Map<String, dynamic>.from(row['data'] as Map)
                            : row;
                        final id =
                            (row['id'] ?? data['id'] ?? '').toString();

                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.verified_outlined),
                            title: Text(
                              (data['studentName'] ??
                                      'Student certificate')
                                  .toString(),
                            ),
                            subtitle: Text(
                              '${data['course'] ?? 'Course'} • '
                              '${data['issuedAt'] ?? data['issueDate'] ?? ''}',
                            ),
                            trailing: IconButton(
                              tooltip: 'Preview private certificate',
                              icon: const Icon(Icons.picture_as_pdf),
                              onPressed: id.isEmpty
                                  ? null
                                  : () => _previewCertificate(context, id),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
                const Divider(height: 32),
                Text(
                  'Eligible students',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
              ],
              ...activeStudents.map(
                (student) => Card(
                  child: ListTile(
                    onTap: () => showDetailsDialog(
                      context,
                      title: 'Certificate details',
                      details: [
                        MapEntry('Student', student.name),
                        MapEntry('Phone', student.phone),
                        MapEntry('Email', student.email),
                        MapEntry('Course', student.course),
                        const MapEntry(
                          'Certificate type',
                          'Course completion certificate',
                        ),
                        MapEntry(
                          'Issue date',
                          DateFormat.yMMMMd().format(DateTime.now()),
                        ),
                        MapEntry('Student ID', student.id),
                        MapEntry(
                          'Status',
                          student.active ? 'Active student' : 'Archived student',
                        ),
                      ],
                    ),
                    leading: const CircleAvatar(
                      child: Icon(Icons.workspace_premium_outlined),
                    ),
                    title: Text(student.name),
                    subtitle: Text('${student.course} • ${student.phone}'),
                    trailing: IconButton(
                      tooltip: 'Preview and print certificate',
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      onPressed: () => _printCertificate(context, student),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _previewCertificate(
    BuildContext context,
    String certificateId,
  ) async {
    try {
      final result = await DriveProApi.instance.get(
        '/v1/certificates/${Uri.encodeComponent(certificateId)}/download',
      );

      final url = (result['downloadUrl'] ?? '').toString();
      if (url.isEmpty || !url.startsWith('https://')) {
        throw StateError(
          'The server did not provide a valid temporary private download link.',
        );
      }

      final response = await http.get(Uri.parse(url));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'Certificate download failed (${response.statusCode}).',
        );
      }

      await Printing.layoutPdf(
        onLayout: (_) async => response.bodyBytes,
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Certificate preview failed: $error')),
        );
      }
    }
  }

  Future<void> _printCertificate(
    BuildContext context,
    Student student,
  ) async {
    if (!ProviderConfig.hasApi) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Certificate issuing requires the DrivePro API. '
              'Please check API configuration.',
            ),
          ),
        );
      }
      return;
    }

    try {
      final studentData = await DriveProApi.instance.get(
        '/v1/students/${Uri.encodeComponent(student.id)}',
      );

      if (studentData['courseCompleted'] != true) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Mark the course completed before issuing a certificate.',
              ),
            ),
          );
        }
        return;
      }

      final schoolResult = await DriveProApi.instance.publicGet('/v1/public/school');
      final schoolData = schoolResult['school'] is Map
          ? Map<String, dynamic>.from(schoolResult['school'] as Map)
          : <String, dynamic>{};
      final schoolName = (schoolData['name'] as String? ?? '').trim().isEmpty
          ? 'DrivePro Driving School'
          : (schoolData['name'] as String).trim();
      final issueDate = DateFormat.yMMMMd().format(DateTime.now());
      final document = pw.Document();

      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(35),
          build: (context) => pw.Container(
            padding: const pw.EdgeInsets.all(28),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.blueGrey, width: 3),
            ),
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                pw.Text(
                  schoolName.toUpperCase(),
                  style: const pw.TextStyle(
                    fontSize: 14,
                    letterSpacing: 3,
                    color: PdfColors.blueGrey,
                  ),
                ),
                pw.SizedBox(height: 18),
                pw.Text(
                  'CERTIFICATE OF COMPLETION',
                  style: pw.TextStyle(
                    fontSize: 28,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.indigo,
                  ),
                ),
                pw.SizedBox(height: 30),
                pw.Text(
                  'This is to certify that',
                  style: const pw.TextStyle(fontSize: 16),
                ),
                pw.SizedBox(height: 12),
                pw.Text(
                  student.name,
                  style: pw.TextStyle(
                    fontSize: 30,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 12),
                pw.Text(
                  'has completed the training course: ${student.course}',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 17),
                ),
                pw.SizedBox(height: 28),
                pw.Text(
                  'Issued on $issueDate',
                  style: const pw.TextStyle(fontSize: 12),
                ),
                pw.Spacer(),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      children: [
                        pw.Container(
                          width: 150,
                          height: 1,
                          color: PdfColors.black,
                        ),
                        pw.SizedBox(height: 6),
                        pw.Text('Instructor signature'),
                      ],
                    ),
                    pw.Column(
                      children: [
                        pw.Container(
                          width: 150,
                          height: 1,
                          color: PdfColors.black,
                        ),
                        pw.SizedBox(height: 6),
                        pw.Text('Authorized signature'),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

      final pdfBytes = await document.save();

      final signature = await DriveProApi.instance.post(
        '/v1/storage/upload-signature',
        {
          'purpose': 'certificate',
          'extension': 'pdf',
          'contentType': 'application/pdf',
        },
      );

      final objectPath = (signature['objectPath'] ?? '').toString();
      if (objectPath.isEmpty) {
        throw StateError(
          'The server did not return a private storage path.',
        );
      }

      final provider = (signature['provider'] ?? '').toString();
      final uploadUrlString = (signature['uploadUrl'] ?? '').toString();

      if (uploadUrlString.isEmpty) {
        throw StateError('The server did not return an upload URL.');
      }

      if (provider == 'firebase_storage' || provider == 's3') {
        final uploadUrl = Uri.parse(uploadUrlString);
        final response = await http.put(
          uploadUrl,
          headers: {'Content-Type': 'application/pdf'},
          body: pdfBytes,
        );

        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw StateError(
            'Private certificate upload failed (${response.statusCode}).',
          );
        }
      } else if (provider == 'cloudinary') {
        final uploadUri = Uri.parse(uploadUrlString);
        final rawUploadUri = uploadUri.replace(
          path: uploadUri.path.replaceFirst(
            '/auto/upload',
            '/raw/upload',
          ),
        );

        final upload = http.MultipartRequest('POST', rawUploadUri);
        upload.fields.addAll({
          'api_key': (signature['apiKey'] ?? '').toString(),
          'timestamp': (signature['timestamp'] ?? '').toString(),
          'folder': (signature['folder'] ?? '').toString(),
          'public_id': (signature['publicId'] ?? '').toString(),
          'type': (signature['type'] ?? '').toString(),
          'signature': (signature['signature'] ?? '').toString(),
        });
        upload.files.add(
          http.MultipartFile.fromBytes(
            'file',
            pdfBytes,
            filename: 'course-completion.pdf',
          ),
        );

        final streamed = await upload.send();
        final response = await http.Response.fromStream(streamed);

        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw StateError(
            'Private certificate upload failed (${response.statusCode}): '
            '${response.body}',
          );
        }
      } else {
        throw StateError('Unsupported storage provider: $provider');
      }

      await DriveProApi.instance.post('/v1/certificates', {
        'studentId': student.id,
        'objectPath': objectPath,
        'fileName': 'course-completion.pdf',
        'contentType': 'application/pdf',
        'issueDate': DateTime.now().toIso8601String(),
      });

      await Printing.layoutPdf(
        onLayout: (_) async => pdfBytes,
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Certificate export failed: $error')),
        );
      }
    }
  }
}
