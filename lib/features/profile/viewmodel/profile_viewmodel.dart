import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/model/app_user.dart';
import '../../auth/model/user_repository.dart';

final profileUserProvider = Provider.autoDispose<AppUser?>((ref) => ref.watch(currentUserProvider));
