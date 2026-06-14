import 'package:supabase_flutter/supabase_flutter.dart';

class UserProfileScope {
  const UserProfileScope({
    required this.fullName,
    required this.batch,
    required this.section,
  });

  final String fullName;
  final String batch;
  final String section;

  bool get hasClassScope => batch.isNotEmpty && section.isNotEmpty;
}

Future<UserProfileScope> loadCurrentUserProfileScope(
  SupabaseClient supabase,
) async {
  final user = supabase.auth.currentUser;
  final metadata = user?.userMetadata ?? {};

  final fallback = UserProfileScope(
    fullName:
        (metadata['full_name'] ?? metadata['name'] ?? 'Unknown').toString(),
    batch: (metadata['batch'] ?? '').toString(),
    section: (metadata['section'] ?? '').toString(),
  );

  if (user == null) return fallback;

  try {
    final profile = await supabase
        .from('profiles')
        .select('full_name, batch, section')
        .eq('id', user.id)
        .maybeSingle();

    if (profile == null) return fallback;

    return UserProfileScope(
      fullName: (profile['full_name'] ?? fallback.fullName).toString(),
      batch: (profile['batch'] ?? fallback.batch).toString(),
      section: (profile['section'] ?? fallback.section).toString(),
    );
  } catch (_) {
    return fallback;
  }
}
