import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'community_api.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_strings.dart';
import 'app_theme.dart';
import 'local_store.dart';
import 'notification_service.dart';
import 'welcome_screen.dart';

class UserGoalItem {
  final String id;
  final String titleTr;
  final String titleEn;
  final bool isLongTerm;
  final DateTime? targetDate;
  bool completed;

  UserGoalItem({
    required this.id,
    required this.titleTr,
    required this.titleEn,
    required this.isLongTerm,
    this.targetDate,
    this.completed = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'titleTr': titleTr,
        'titleEn': titleEn,
        'isLongTerm': isLongTerm,
        'targetDate': targetDate?.toIso8601String(),
        'completed': completed,
      };

  factory UserGoalItem.fromJson(Map<String, dynamic> j) => UserGoalItem(
        id: (j['id'] ?? '').toString(),
        titleTr: (j['titleTr'] ?? '').toString(),
        titleEn: (j['titleEn'] ?? '').toString(),
        isLongTerm: j['isLongTerm'] == true,
        targetDate: j['targetDate'] is String
            ? DateTime.tryParse(j['targetDate'] as String)
            : null,
        completed: j['completed'] == true,
      );
}

class ProfileScreen extends StatefulWidget {
  final AppLanguage language;
  final VoidCallback? onToggleLanguage;
  final int? currentUserXp;
  final int? currentUserStreak;
  final String? currentUsername;
  final String? currentDisplayName;
  final String? currentBio;
  final Uint8List? avatarBytes;
  final void Function({
    required String username,
    required String displayName,
    required String bio,
    Uint8List? avatarBytes,
  })? onProfileUpdated;

  const ProfileScreen({
    super.key,
    required this.language,
    this.onToggleLanguage,
    this.currentUserXp = 0,
    this.currentUserStreak = 0,
    this.currentUsername = 'zirvuser',
    this.currentDisplayName = 'Sen',
    this.currentBio = '',
    this.avatarBytes,
    this.onProfileUpdated,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late String _username;
  late String _displayName;
  late String _bio;
  Uint8List? _avatarBytes;

  String get currentUsername => _username;

  List<UserGoalItem> _goals = [
    UserGoalItem(
      id: 'g1',
      titleTr: 'Her gün 45 dk kesintisiz odaklanma oturumu',
      titleEn: '45 min uninterrupted focus session daily',
      isLongTerm: false,
      completed: false,
    ),
    UserGoalItem(
      id: 'g2',
      titleTr: '21 günlük sabah rutini ve okuma serisini kurmak',
      titleEn: 'Build a 21-day morning & reading streak',
      isLongTerm: false,
      completed: false,
    ),
    UserGoalItem(
      id: 'g3',
      titleTr: '3 aylık hedef planını aksatmadan tamamlamak',
      titleEn: 'Complete the 3-month goal roadmap consistently',
      isLongTerm: true,
      completed: false,
    ),
    UserGoalItem(
      id: 'g4',
      titleTr: 'Yıl sonunda yüksek disiplin ve istikrar seviyesine ulaşmak',
      titleEn: 'Reach high discipline and consistency by year-end',
      isLongTerm: true,
      completed: false,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _syncFromWidget();
    final savedGoals = LocalStore.loadGoals();
    if (savedGoals != null) {
      _goals = savedGoals.map(UserGoalItem.fromJson).toList();
    }
    _syncGoalNotifications();
  }

  void _saveGoals() {
    LocalStore.saveGoals(_goals.map((g) => g.toJson()).toList());
    _syncGoalNotifications();
  }

  void _syncGoalNotifications() {
    NotificationService.syncGoalReminders(
      language: widget.language,
      goals: _goals.map((g) => g.toJson()).toList(),
    );
  }

  void _syncFromWidget() {
    final rawUsername = widget.currentUsername?.toString() ?? 'zirvuser';
    _username = _sanitizeUsername(rawUsername);

    final rawDisplay = widget.currentDisplayName?.toString().trim() ?? '';
    _displayName = rawDisplay.isEmpty ? 'Sen' : rawDisplay;

    _bio = widget.currentBio?.toString() ?? '';
    _avatarBytes = widget.avatarBytes;
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.avatarBytes != widget.avatarBytes) {
      _avatarBytes = widget.avatarBytes;
    }
    if (oldWidget.currentUsername != widget.currentUsername ||
        oldWidget.currentDisplayName != widget.currentDisplayName ||
        oldWidget.currentBio != widget.currentBio) {
      _syncFromWidget();
    }
    if (oldWidget.language != widget.language) {
      _syncGoalNotifications();
    }
  }

  String _sanitizeUsername(String? raw) {
    if (raw == null) return 'zirvuser';
    final lower = raw.toLowerCase();
    final cleaned = lower.replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (cleaned.isEmpty || cleaned == 'becomeuser') return 'zirvuser';
    return cleaned;
  }

  String? _validateUsername(String value, bool isTr) {
    if (value.isEmpty) {
      return isTr
          ? 'Kullanıcı adı boş bırakılamaz.'
          : 'Username cannot be empty.';
    }
    if (value.length < 3) {
      return isTr
          ? 'En az 3 karakter olmalı (sadece küçük harf ve rakam).'
          : 'Must be at least 3 chars (lowercase letters & digits only).';
    }
    if (!RegExp(r'^[a-z0-9]+$').hasMatch(value)) {
      return isTr
          ? 'Sadece küçük harf (a-z) ve rakam (0-9) kullanılabilir.'
          : 'Only lowercase letters (a-z) and digits (0-9) are allowed.';
    }
    return null;
  }

  String _formatDateLabel(DateTime date, bool isTr) {
    const monthsTr = [
      'Oca',
      'Şub',
      'Mar',
      'Nis',
      'May',
      'Haz',
      'Tem',
      'Ağu',
      'Eyl',
      'Eki',
      'Kas',
      'Ara',
    ];
    const monthsEn = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final monthStr = isTr ? monthsTr[date.month - 1] : monthsEn[date.month - 1];
    return '${date.day} $monthStr ${date.year}';
  }

  /// Telefonun galerisinden profil fotoğrafı seçer (küçültülmüş JPEG).
  Future<Uint8List?> _pickAvatar(bool isTr) async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      if (file == null) return null;
      return await file.readAsBytes();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(isTr
              ? 'Fotoğraflara erişilemedi. Ayarlar > ZİRV > Fotoğraflar\'dan izin ver.'
              : 'Could not access photos. Allow it in Settings > ZİRV > Photos.'),
        ));
      }
      return null;
    }
  }

  void _openEditProfileSheet(bool isTr, BecomePalette palette) {
    final nameController = TextEditingController(text: _displayName);
    final usernameController = TextEditingController(text: _username);
    final bioController = TextEditingController(text: _bio);
    Uint8List? tempBytes = _avatarBytes;
    bool tempPublic = LocalStore.avatarPublic;
    String? usernameError;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final sheetPalette = BecomePalette.of(context);
            final bottomInset = MediaQuery.of(context).viewInsets.bottom;

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isTr ? 'Profili Düzenle' : 'Edit Profile',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: sheetPalette.textPrimary,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: Icon(
                          Icons.close_rounded,
                          color: sheetPalette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Column(
                      children: [
                        Stack(
                          children: [
                            GestureDetector(
                              onTap: () async {
                                final picked = await _pickAvatar(isTr);
                                if (picked != null) {
                                  setModalState(() => tempBytes = picked);
                                }
                              },
                              child: CircleAvatar(
                              radius: 42,
                              backgroundColor:
                                  sheetPalette.slateBlue.withOpacity(0.14),
                              backgroundImage: tempBytes != null
                                  ? MemoryImage(tempBytes!)
                                  : null,
                              child: tempBytes == null
                                  ? Text(
                                      (nameController.text.isNotEmpty
                                              ? nameController.text[0]
                                              : 'Z')
                                          .toUpperCase(),
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 28,
                                        fontWeight: FontWeight.w800,
                                        color: sheetPalette.slateBlue,
                                      ),
                                    )
                                  : null,
                            ),
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: GestureDetector(
                                onTap: () async {
                                  if (tempBytes != null) {
                                    setModalState(() => tempBytes = null);
                                    return;
                                  }
                                  final picked = await _pickAvatar(isTr);
                                  if (picked != null) {
                                    setModalState(() => tempBytes = picked);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: sheetPalette.heroCard,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    tempBytes != null
                                        ? Icons.delete_outline_rounded
                                        : Icons.camera_alt_rounded,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isTr
                              ? 'Fotoğraf seçmek için dokun'
                              : 'Tap to choose a photo',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: sheetPalette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: tempPublic,
                    onChanged: (v) => setModalState(() => tempPublic = v),
                    title: Text(
                      isTr ? 'Fotoğrafım herkese açık' : 'Photo visible to everyone',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: sheetPalette.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      tempPublic
                          ? (isTr
                              ? 'Toplulukta ve Arena\'da diğer kullanıcılar görür.'
                              : 'Others see it in Community and Arena.')
                          : (isTr
                              ? 'Gizli: sadece sen görürsün, diğerleri baş harfini görür.'
                              : 'Private: only you see it, others see your initial.'),
                      style: TextStyle(
                          fontSize: 12, color: sheetPalette.textSecondary),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isTr ? 'Ad Soyad / Görünen İsim' : 'Display Name',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: sheetPalette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameController,
                    maxLength: 32,
                    style: TextStyle(color: sheetPalette.textPrimary),
                    decoration: InputDecoration(
                      counterText: '',
                      filled: true,
                      fillColor: sheetPalette.surfaceAlt,
                      hintText: isTr ? 'Örn: Ali Kaya' : 'e.g. Alex Taylor',
                      hintStyle: TextStyle(color: sheetPalette.textSecondary),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: sheetPalette.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: sheetPalette.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isTr ? 'Kullanıcı Adı' : 'Username',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: sheetPalette.textPrimary,
                        ),
                      ),
                      Text(
                        isTr
                            ? 'Sadece küçük harf & rakam'
                            : 'Lowercase & numbers only',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: sheetPalette.slateBlue,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: usernameController,
                    maxLength: 20,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: TextStyle(color: sheetPalette.textPrimary),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[a-z0-9]')),
                    ],
                    onChanged: (val) {
                      final sanitized = val.toLowerCase().replaceAll(
                            RegExp(r'[^a-z0-9]'),
                            '',
                          );
                      if (sanitized != val) {
                        usernameController.value = TextEditingValue(
                          text: sanitized,
                          selection: TextSelection.collapsed(
                            offset: sanitized.length,
                          ),
                        );
                      }
                      setModalState(() {
                        usernameError = _validateUsername(sanitized, isTr);
                      });
                    },
                    decoration: InputDecoration(
                      counterText: '',
                      prefixText: '@',
                      prefixStyle: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w700,
                        color: sheetPalette.slateBlue,
                      ),
                      errorText: usernameError,
                      filled: true,
                      fillColor: sheetPalette.surfaceAlt,
                      hintText: 'kullaniciadi123',
                      hintStyle: TextStyle(color: sheetPalette.textSecondary),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: sheetPalette.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: sheetPalette.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isTr ? 'Biyografi' : 'Bio',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: sheetPalette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: bioController,
                    maxLines: 3,
                    maxLength: 160,
                    style: TextStyle(color: sheetPalette.textPrimary),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: sheetPalette.surfaceAlt,
                      hintText: isTr
                          ? 'Hedeflerinden, çalışma düzeninden veya seni motive eden şeyden bahset...'
                          : 'Share your goals, routine, or what keeps you focused...',
                      hintStyle: TextStyle(color: sheetPalette.textSecondary),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: sheetPalette.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: sheetPalette.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: sheetPalette.slateBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () async {
                        final cleanUser =
                            _sanitizeUsername(usernameController.text);
                        final err = _validateUsername(cleanUser, isTr);
                        if (err != null) {
                          setModalState(() => usernameError = err);
                          return;
                        }

                        final cleanName = nameController.text.trim().isEmpty
                            ? (isTr ? 'Sen' : 'You')
                            : nameController.text.trim();

                        // Kullanıcı adı sunucuda benzersiz olarak ayrılır.
                        final claim = await CommunityApi.claimProfile(
                          username: cleanUser,
                          displayName: cleanName,
                        );
                        if (claim == ClaimResult.taken) {
                          setModalState(() => usernameError = isTr
                              ? 'Bu kullanıcı adı alınmış, başka bir tane dene.'
                              : 'This username is taken, try another one.');
                          return;
                        }
                        if (claim == ClaimResult.offline) {
                          setModalState(() => usernameError = isTr
                              ? 'Kullanıcı adı kontrol edilemedi. İnternet bağlantını kontrol edip tekrar dene.'
                              : 'Could not verify the username. Check your connection and try again.');
                          return;
                        }
                        if (!mounted) return;
                        final cleanBio = bioController.text.trim();

                        setState(() {
                          _username = cleanUser;
                          _displayName = cleanName;
                          _bio = cleanBio;
                          _avatarBytes = tempBytes;
                        });

                        LocalStore.setAvatarPublic(tempPublic);
                        CommunityApi.setAvatar(tempBytes, isPublic: tempPublic);

                        widget.onProfileUpdated?.call(
                          username: _username,
                          displayName: _displayName,
                          bio: _bio,
                          avatarBytes: _avatarBytes,
                        );

                        Navigator.pop(sheetContext);
                      },
                      child: Text(
                        isTr ? 'Değişiklikleri Kaydet' : 'Save Profile',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _openAddGoalSheet(
    bool isTr,
    BecomePalette palette, {
    required bool defaultLongTerm,
  }) {
    final goalController = TextEditingController();
    bool isLong = defaultLongTerm;
    final now = DateTime.now();
    DateTime selectedDate = isLong
        ? DateTime(now.year, now.month + 3, now.day)
        : DateTime(now.year, now.month, now.day + 7);
    String? dateError;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final sheetPalette = BecomePalette.of(context);
            final bottomInset = MediaQuery.of(context).viewInsets.bottom;

            return Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isTr ? 'Yeni Hedef Ekle' : 'Add New Goal',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: sheetPalette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(isTr ? 'Kısa Vade' : 'Short-Term'),
                          ),
                          selected: !isLong,
                          selectedColor: sheetPalette.slateBlue,
                          backgroundColor: sheetPalette.surfaceAlt,
                          labelStyle: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: !isLong
                                ? Colors.white
                                : sheetPalette.textPrimary,
                          ),
                          onSelected: (_) => setModalState(() {
                            isLong = false;
                            selectedDate =
                                DateTime(now.year, now.month, now.day + 7);
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(isTr ? 'Uzun Vade' : 'Long-Term'),
                          ),
                          selected: isLong,
                          selectedColor: sheetPalette.sageGreen,
                          backgroundColor: sheetPalette.surfaceAlt,
                          labelStyle: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: isLong
                                ? Colors.white
                                : sheetPalette.textPrimary,
                          ),
                          onSelected: (_) => setModalState(() {
                            isLong = true;
                            selectedDate =
                                DateTime(now.year, now.month + 3, now.day);
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: goalController,
                    autofocus: true,
                    maxLines: 2,
                    style: TextStyle(color: sheetPalette.textPrimary),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: sheetPalette.surfaceAlt,
                      hintText: isTr
                          ? 'Hedefini yaz (örn: Her gün 30 dk İngilizce pratik)'
                          : 'Enter your goal (e.g. Practice English 30m daily)',
                      hintStyle: TextStyle(color: sheetPalette.textSecondary),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: sheetPalette.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: sheetPalette.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isTr
                        ? 'Hangi tarihe eklensin? (Hedef Tarihi)'
                        : 'Which date should this be added to?',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: sheetPalette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateTime(now.year, now.month, now.day),
                        lastDate: DateTime(now.year + 5, 12, 31),
                      );
                      if (picked != null) {
                        setModalState(() {
                          selectedDate = picked;
                          dateError = null;
                        });
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      decoration: BoxDecoration(
                        color: sheetPalette.surfaceAlt,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: dateError != null
                              ? Colors.redAccent
                              : sheetPalette.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_month_rounded,
                            size: 19,
                            color: isLong
                                ? sheetPalette.sageGreen
                                : sheetPalette.slateBlue,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _formatDateLabel(selectedDate, isTr),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: sheetPalette.textPrimary,
                              ),
                            ),
                          ),
                          Text(
                            isTr ? 'Tarih Seç' : 'Pick Date',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: sheetPalette.slateBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (dateError != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      dateError!,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        color: Colors.redAccent,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: sheetPalette.slateBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        final text = goalController.text.trim();
                        if (text.isEmpty) return;

                        setState(() {
                          _goals.add(
                            UserGoalItem(
                              id: 'goal_${DateTime.now().millisecondsSinceEpoch}',
                              titleTr: text,
                              titleEn: text,
                              isLongTerm: isLong,
                              targetDate: selectedDate,
                            ),
                          );
                        });
                        _saveGoals();
                        Navigator.pop(sheetContext);
                      },
                      child: Text(
                        isTr ? 'Hedefi Kaydet' : 'Add Goal',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTr = widget.language == AppLanguage.tr;
    final palette = BecomePalette.of(context);
    final shortTermGoals = _goals.where((g) => !g.isLongTerm).toList();
    final longTermGoals = _goals.where((g) => g.isLongTerm).toList();
    final safeXp = widget.currentUserXp ?? 0;
    final safeStreak = widget.currentUserStreak ?? 0;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          isTr ? 'Profilim' : 'Profile',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            fontSize: 19,
            color: palette.textPrimary,
          ),
        ),
        centerTitle: true,
        actions: [
          if (widget.onToggleLanguage != null)
            TextButton(
              onPressed: widget.onToggleLanguage,
              child: Text(
                isTr ? 'EN' : 'TR',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  color: palette.slateBlue,
                ),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: palette.border),
              boxShadow: [
                BoxShadow(
                  color: palette.shadow,
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: palette.slateBlue.withOpacity(0.14),
                      backgroundImage: _avatarBytes != null
                          ? MemoryImage(_avatarBytes!)
                          : null,
                      child: _avatarBytes == null
                          ? Text(
                              (_displayName.isNotEmpty ? _displayName[0] : 'Z')
                                  .toUpperCase(),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: palette.slateBlue,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '@$_username',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: palette.slateBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _openEditProfileSheet(isTr, palette),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.textPrimary,
                        side: BorderSide(color: palette.border),
                        backgroundColor: palette.surfaceAlt,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      icon: const Icon(Icons.edit_rounded, size: 15),
                      label: Text(
                        isTr ? 'Düzenle' : 'Edit',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  _bio.isNotEmpty
                      ? _bio
                      : (isTr
                          ? 'Henüz biyografi eklenmedi. Hedeflerini ve odağını tanıtmak için düzenle butonuna bas.'
                          : 'No bio yet. Tap Edit to introduce your goals and focus.'),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    height: 1.45,
                    color: _bio.isNotEmpty
                        ? palette.textPrimary
                        : palette.textSecondary,
                    fontStyle:
                        _bio.isNotEmpty ? FontStyle.normal : FontStyle.italic,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: palette.heroCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: palette.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.local_fire_department_rounded,
                              color: Color(0xFFFB923C),
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$safeStreak',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  isTr ? 'Günlük Seri' : 'Day Streak',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: palette.heroCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: palette.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              color: Color(0xFFFACC15),
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$safeXp XP',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  isTr ? 'Toplam Puan' : 'Total XP',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _GoalSectionCard(
            title: isTr ? 'Kısa Vade Hedeflerim' : 'Short-Term Goals',
            badgeText: isTr ? 'Günlük / Haftalık' : 'Daily / Weekly',
            accentColor: palette.slateBlue,
            palette: palette,
            goals: shortTermGoals,
            isTr: isTr,
            formatDate: (d) => _formatDateLabel(d, isTr),
            onAddTap: () =>
                _openAddGoalSheet(isTr, palette, defaultLongTerm: false),
            onToggleGoal: (goal) {
              setState(() => goal.completed = !goal.completed);
              _saveGoals();
            },
            onDeleteGoal: (goal) {
              setState(() => _goals.removeWhere((item) => item.id == goal.id));
              _saveGoals();
            },
          ),
          const SizedBox(height: 16),
          _GoalSectionCard(
            title: isTr ? 'Uzun Vade Hedeflerim' : 'Long-Term Goals',
            badgeText: isTr ? 'Aylık / Yıllık' : 'Monthly / Yearly',
            accentColor: palette.sageGreen,
            palette: palette,
            goals: longTermGoals,
            isTr: isTr,
            formatDate: (d) => _formatDateLabel(d, isTr),
            onAddTap: () =>
                _openAddGoalSheet(isTr, palette, defaultLongTerm: true),
            onToggleGoal: (goal) {
              setState(() => goal.completed = !goal.completed);
              _saveGoals();
            },
            onDeleteGoal: (goal) {
              setState(() => _goals.removeWhere((item) => item.id == goal.id));
              _saveGoals();
            },
          ),
          const SizedBox(height: 28),
          Center(
            child: TextButton.icon(
              onPressed: () => _confirmDeleteAccount(isTr),
              style: TextButton.styleFrom(
                foregroundColor: Colors.redAccent,
              ),
              icon: const Icon(Icons.delete_forever_rounded, size: 18),
              label: Text(
                isTr ? 'Hesabımı ve verilerimi sil' : 'Delete my account and data',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Topluluk hesabını (kullanıcı adı, fotoğraf, paylaşımlar, yorumlar)
  /// sunucudan, plan/hedef/profil verilerini cihazdan kalıcı olarak siler.
  Future<void> _confirmDeleteAccount(bool isTr) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isTr ? 'Hesabını sil' : 'Delete account'),
        content: Text(isTr
            ? 'Topluluk hesabın (kullanıcı adın, profil fotoğrafın, paylaşımların, yorumların ve desteklerin) sunucudan; planın, hedeflerin ve profil bilgilerin bu cihazdan kalıcı olarak silinecek. Bu işlem geri alınamaz.'
            : 'Your community account (username, profile photo, posts, comments and cheers) will be permanently deleted from our server, and your plan, goals and profile will be deleted from this device. This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isTr ? 'Vazgeç' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: Text(isTr ? 'Kalıcı olarak sil' : 'Delete permanently'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final hadServerAccount = await CommunityApi.hasProfile();
    final deleted = await CommunityApi.deleteAccount();
    if (hadServerAccount && !deleted) {
      messenger.showSnackBar(SnackBar(
        content: Text(isTr
            ? 'Bağlantı kurulamadı, hesabın silinemedi. Lütfen tekrar dene.'
            : 'Could not connect; your account was not deleted. Please try again.'),
      ));
      return;
    }
    await LocalStore.clearAll();
    await NotificationService.cancelAll();
    messenger.showSnackBar(SnackBar(
      content: Text(isTr
          ? 'Hesabın ve tüm verilerin silindi.'
          : 'Your account and all data have been deleted.'),
    ));
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      (route) => false,
    );
  }
}

class _GoalSectionCard extends StatelessWidget {
  final String title;
  final String badgeText;
  final Color accentColor;
  final BecomePalette palette;
  final List<UserGoalItem> goals;
  final bool isTr;
  final String Function(DateTime) formatDate;
  final VoidCallback onAddTap;
  final ValueChanged<UserGoalItem> onToggleGoal;
  final ValueChanged<UserGoalItem> onDeleteGoal;

  const _GoalSectionCard({
    required this.title,
    required this.badgeText,
    required this.accentColor,
    required this.palette,
    required this.goals,
    required this.isTr,
    required this.formatDate,
    required this.onAddTap,
    required this.onToggleGoal,
    required this.onDeleteGoal,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: palette.shadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      badgeText,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                onPressed: onAddTap,
                style: IconButton.styleFrom(
                  backgroundColor: accentColor.withOpacity(0.14),
                  foregroundColor: accentColor,
                ),
                icon: const Icon(Icons.add_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (goals.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                isTr
                    ? 'Bu kategoride henüz hedef yok. + butonuyla ekleyebilirsin.'
                    : 'No goals here yet. Tap + to add one.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: palette.textSecondary,
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: goals.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final goal = goals[index];
                final text = isTr ? goal.titleTr : goal.titleEn;

                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: goal.completed
                        ? palette.successSurface
                        : palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: goal.completed
                          ? palette.sageGreen.withOpacity(0.45)
                          : palette.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => onToggleGoal(goal),
                        child: Icon(
                          goal.completed
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: goal.completed
                              ? palette.sageGreen
                              : accentColor,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => onToggleGoal(goal),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                text,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: goal.completed
                                      ? palette.textSecondary
                                      : palette.textPrimary,
                                  decoration: goal.completed
                                      ? TextDecoration.lineThrough
                                      : TextDecoration.none,
                                ),
                              ),
                              if (goal.targetDate != null) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.event_rounded,
                                      size: 13,
                                      color: accentColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      formatDate(goal.targetDate!),
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: accentColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => onDeleteGoal(goal),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 17,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}