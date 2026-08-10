// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class L10nAr extends L10n {
  L10nAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'لعبة الأشكال';

  @override
  String get tagline => 'اصنع ثلاثة. ثلاث طرق للفوز.';

  @override
  String get play => 'العب';

  @override
  String get playOffline => 'لعب بدون إنترنت';

  @override
  String get playOnline => 'لعب أونلاين';

  @override
  String get passAndPlay => 'مرر والعب';

  @override
  String get vsComputer => 'ضد الكمبيوتر';

  @override
  String get quickMatch => 'مباراة سريعة';

  @override
  String get playWithFriend => 'العب مع صديق';

  @override
  String get privateRoom => 'غرفة خاصة';

  @override
  String get resumeGame => 'متابعة اللعبة';

  @override
  String get friends => 'الأصدقاء';

  @override
  String get chats => 'المحادثات';

  @override
  String get profile => 'الملف الشخصي';

  @override
  String get leaderboard => 'المتصدرون';

  @override
  String get settings => 'الإعدادات';

  @override
  String get tutorial => 'كيف تلعب';

  @override
  String get puzzles => 'الألغاز';

  @override
  String get players => 'اللاعبون';

  @override
  String get difficulty => 'المستوى';

  @override
  String get opponents => 'الخصوم';

  @override
  String get advanced => 'خيارات متقدمة';

  @override
  String get start => 'ابدأ';

  @override
  String get cancel => 'إلغاء';

  @override
  String get close => 'إغلاق';

  @override
  String get back => 'رجوع';

  @override
  String get confirm => 'تأكيد';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get ok => 'حسنًا';

  @override
  String get done => 'تم';

  @override
  String get skip => 'تخطي';

  @override
  String get next => 'التالي';

  @override
  String playerCountLabel(int count) {
    return '$count لاعبين';
  }

  @override
  String youPlusBots(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'أنت + $count روبوتات',
      one: 'أنت + روبوت',
    );
    return '$_temp0';
  }

  @override
  String get difficultyEasy => 'سهل';

  @override
  String get difficultyMedium => 'متوسط';

  @override
  String get difficultyHard => 'صعب';

  @override
  String get difficultyVeryHard => 'صعب جدًا';

  @override
  String get difficultyMaster => 'محترف';

  @override
  String get difficultyEasyDesc => 'لتعلم الأساسيات';

  @override
  String get difficultyMediumDesc => 'لعب عادي متزن';

  @override
  String get difficultyHardDesc => 'يعاقب على الأخطاء';

  @override
  String get difficultyVeryHardDesc => 'نادرًا ما يخطئ';

  @override
  String get difficultyMasterDesc => 'شبه مثالي';

  @override
  String get turnTimer => 'مؤقت الدور';

  @override
  String get timerOff => 'بدون';

  @override
  String timerSeconds(int seconds) {
    return '$seconds ث';
  }

  @override
  String get winConditions => 'شروط الفوز';

  @override
  String get conditionSameSize => 'ثلاثة بنفس الحجم في خط';

  @override
  String get conditionOrdered => 'تصاعدي أو تنازلي';

  @override
  String get conditionConcentric => 'الأحجام الثلاثة في مربع واحد';

  @override
  String get conditionsAtLeastOne => 'أبقِ شرط فوز واحدًا على الأقل مفعّلًا.';

  @override
  String get teamsMode => 'فرق (٢ ضد ٢)';

  @override
  String get yourColour => 'لونك';

  @override
  String get colourRed => 'أحمر';

  @override
  String get colourBlue => 'أزرق';

  @override
  String get colourGreen => 'أخضر';

  @override
  String get colourYellow => 'أصفر';

  @override
  String get sizeSmall => 'صغير';

  @override
  String get sizeMedium => 'متوسط';

  @override
  String get sizeLarge => 'كبير';

  @override
  String get yourTurn => 'دورك';

  @override
  String seatTurn(String name) {
    return 'دور $name';
  }

  @override
  String get thinking => 'يفكر…';

  @override
  String get youWin => 'فزت!';

  @override
  String get youLose => 'خسرت';

  @override
  String seatWins(String name) {
    return 'فاز $name!';
  }

  @override
  String get itsADraw => 'تعادل';

  @override
  String get doubleWin => 'فوز مزدوج!';

  @override
  String get winSameSize => 'نفس الحجم!';

  @override
  String get winOrdered => 'تصاعدي!';

  @override
  String get winConcentric => 'متحد المركز!';

  @override
  String get rematch => 'إعادة المباراة';

  @override
  String get analyze => 'تحليل';

  @override
  String get share => 'مشاركة';

  @override
  String get home => 'الرئيسية';

  @override
  String get resign => 'انسحاب';

  @override
  String get resignConfirm => 'هل تريد الانسحاب من هذه المباراة؟';

  @override
  String get undo => 'تراجع';

  @override
  String get hint => 'تلميح';

  @override
  String get pause => 'إيقاف مؤقت';

  @override
  String get resume => 'متابعة';

  @override
  String get newGame => 'لعبة جديدة';

  @override
  String get quitGame => 'الخروج من اللعبة';

  @override
  String get quitConfirm => 'هل تريد مغادرة المباراة؟ سيضيع تقدمك.';

  @override
  String get hintWinsNow => 'هذه الحركة تفوز بالمباراة.';

  @override
  String get hintBlocks => 'اسدّ هذا وإلا ستخسر في الدور القادم.';

  @override
  String get hintFork => 'هذه الحركة تصنع تهديدين في وقت واحد.';

  @override
  String get hintThreat => 'هذه الحركة تمهّد لحركة فائزة.';

  @override
  String get hintPositional => 'حركة تطوير جيدة.';

  @override
  String noPiecesLeft(String size) {
    return 'لا توجد قطع $size متبقية';
  }

  @override
  String get slotTaken => 'هذا المكان مشغول';

  @override
  String get notYourTurn => 'ليس دورك';

  @override
  String get signIn => 'تسجيل الدخول';

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String get continueAsGuest => 'المتابعة كضيف';

  @override
  String get signInToPlayOnline => 'سجّل الدخول للعب أونلاين';

  @override
  String get displayName => 'الاسم المعروض';

  @override
  String get chooseAvatar => 'اختر صورة';

  @override
  String get saveProfile => 'حفظ';

  @override
  String get guest => 'ضيف';

  @override
  String get online => 'متصل';

  @override
  String get offline => 'غير متصل';

  @override
  String get away => 'بعيد';

  @override
  String get inGame => 'داخل مباراة';

  @override
  String get watch => 'مشاهدة';

  @override
  String get invite => 'دعوة';

  @override
  String get spectating => 'مشاهدة';

  @override
  String get searchingForPlayers => 'جارٍ البحث عن لاعبين…';

  @override
  String get searchingWidening => 'توسيع نطاق البحث…';

  @override
  String get addingComputerPlayer => 'إضافة لاعب كمبيوتر';

  @override
  String get waitingForPlayers => 'في انتظار اللاعبين…';

  @override
  String get roomCode => 'رمز الغرفة';

  @override
  String get createRoom => 'إنشاء غرفة';

  @override
  String get joinRoom => 'انضمام لغرفة';

  @override
  String get enterRoomCode => 'أدخل رمز الغرفة';

  @override
  String get shareRoomCode => 'شارك هذا الرمز مع أصدقائك';

  @override
  String get invalidRoomCode => 'هذا الرمز غير صالح أو منتهي الصلاحية';

  @override
  String get roomFull => 'هذه الغرفة ممتلئة';

  @override
  String get startWithBots => 'ابدأ مع روبوتات';

  @override
  String get publicMatch => 'مباراة عامة';

  @override
  String get lookingForOpponent => 'جارٍ البحث عن خصم';

  @override
  String get cancelSearch => 'إلغاء البحث';

  @override
  String get leaveLobby => 'مغادرة الغرفة';

  @override
  String get inviteFriends => 'دعوة الأصدقاء';

  @override
  String inviteShareText(String code, String link) {
    return 'انضم إلى غرفتي في Shapes Game!\nالرمز: $code\n$link';
  }

  @override
  String inviteSent(String name) {
    return 'تم إرسال الدعوة إلى $name';
  }

  @override
  String get invitedYouToPlay => 'دعاك إلى مباراة';

  @override
  String get joinGame => 'انضم';

  @override
  String get noFriendsOnline => 'لا يوجد أصدقاء متصلون الآن';

  @override
  String get edit => 'تعديل';

  @override
  String get delete => 'حذف';

  @override
  String get edited => 'معدّلة';

  @override
  String get editMessage => 'تعديل الرسالة';

  @override
  String get deleteMessageConfirm => 'حذف هذه الرسالة؟';

  @override
  String get editWindowClosed => 'يمكن تعديل الرسائل خلال ١٥ دقيقة فقط';

  @override
  String get save => 'حفظ';

  @override
  String opponentLeft(String name) {
    return '$name غادر المباراة';
  }

  @override
  String get leaveGameForfeits => 'المغادرة تعني الانسحاب. سيفوز خصمك.';

  @override
  String get roomClosed => 'تم إغلاق هذه الغرفة';

  @override
  String opponentDisconnectedWin(String name) {
    return '$name انقطع اتصاله — أنت الفائز';
  }

  @override
  String get waitingForRematch => 'في انتظار بقية اللاعبين…';

  @override
  String get playAgain => 'العب مرة أخرى';

  @override
  String get copy => 'نسخ';

  @override
  String get copied => 'تم النسخ';

  @override
  String get youAreHost => 'أنت المضيف';

  @override
  String get openSeat => 'مقعد شاغر';

  @override
  String seatsFilled(int filled, int total) {
    return '$filled من $total مقاعد ممتلئة';
  }

  @override
  String get waitingLongOfferBots => 'الانتظار يطول؟ ابدأ الآن ضد الروبوتات.';

  @override
  String get onlineNow => 'متصل الآن';

  @override
  String get errorSignIn => 'تعذّر تسجيل الدخول — تحقق من اتصالك';

  @override
  String get errorPermission => 'رفض الخادم هذا الإجراء';

  @override
  String get startNow => 'ابدأ الآن';

  @override
  String get reconnecting => 'جارٍ إعادة الاتصال…';

  @override
  String opponentDisconnected(String name) {
    return 'انقطع اتصال $name';
  }

  @override
  String waitingForOpponent(String name) {
    return 'في انتظار $name…';
  }

  @override
  String get moveFailed => 'تعذّر إرسال حركتك — اضغط للمحاولة';

  @override
  String get gameEnded => 'انتهت هذه المباراة';

  @override
  String get addFriend => 'إضافة صديق';

  @override
  String get friendCode => 'رمز الصديق';

  @override
  String get yourFriendCode => 'رمزك';

  @override
  String get enterFriendCode => 'أدخل رمز صديق';

  @override
  String get searchByName => 'بحث بالاسم';

  @override
  String get recentOpponents => 'خصوم سابقون';

  @override
  String get friendRequests => 'الطلبات';

  @override
  String get accept => 'قبول';

  @override
  String get decline => 'رفض';

  @override
  String get requestSent => 'تم إرسال الطلب';

  @override
  String get noFriendsYet => 'لا يوجد أصدقاء بعد. شارك رمزك لإضافة البعض.';

  @override
  String get removeFriend => 'إزالة صديق';

  @override
  String get block => 'حظر';

  @override
  String get unblock => 'إلغاء الحظر';

  @override
  String get report => 'إبلاغ';

  @override
  String get message => 'رسالة';

  @override
  String get sendMessage => 'إرسال رسالة';

  @override
  String get typeAMessage => 'اكتب رسالة…';

  @override
  String get noMessagesYet => 'لا توجد رسائل بعد';

  @override
  String get emotesOnly => 'التعبيرات فقط — أضيفا بعضكما كأصدقاء للدردشة';

  @override
  String get slowDown => 'على مهلك قليلًا';

  @override
  String get stats => 'الإحصائيات';

  @override
  String get gamesPlayed => 'لعبت';

  @override
  String get gamesWon => 'فزت';

  @override
  String get winRate => 'نسبة الفوز';

  @override
  String get currentStreak => 'سلسلة';

  @override
  String get bestStreak => 'أفضل سلسلة';

  @override
  String get rating => 'التصنيف';

  @override
  String get byPlayerCount => 'حسب عدد اللاعبين';

  @override
  String get byWinCondition => 'حسب شرط الفوز';

  @override
  String get gameHistory => 'السجل';

  @override
  String get noGamesYet => 'لم تلعب أي مباراة بعد';

  @override
  String get sound => 'الصوت';

  @override
  String get music => 'الموسيقى';

  @override
  String get haptics => 'الاهتزاز';

  @override
  String get language => 'اللغة';

  @override
  String get theme => 'المظهر';

  @override
  String get colourblindMode => 'علامات عمى الألوان';

  @override
  String get colourblindModeDesc => 'إضافة علامة شكل لكل قطعة';

  @override
  String get reduceMotion => 'تقليل الحركة';

  @override
  String get presenceVisibility => 'إظهار حالتي عند الاتصال';

  @override
  String get allowStrangerChat => 'السماح بالدردشة مع الغرباء';

  @override
  String get allowStrangerChatDesc => 'معطّل افتراضيًا. التعبيرات تعمل دائمًا.';

  @override
  String get allowSpectators => 'السماح للأصدقاء بمشاهدة مبارياتي';

  @override
  String get deleteAccount => 'حذف الحساب';

  @override
  String get deleteAccountConfirm =>
      'سيؤدي هذا إلى حذف ملفك وإحصائياتك وأصدقائك نهائيًا. لا يمكن التراجع.';

  @override
  String get privacyPolicy => 'سياسة الخصوصية';

  @override
  String get termsOfService => 'شروط الخدمة';

  @override
  String get about => 'حول التطبيق';

  @override
  String get tutorialStep1Title => 'ضع قطعة';

  @override
  String get tutorialStep1Body => 'اضغط على حجم من صينيتك، ثم اضغط على مربع.';

  @override
  String get tutorialStep2Title => 'ثلاثة بنفس الحجم';

  @override
  String get tutorialStep2Body => 'أكمل الصف بقطعتك الصغيرة الثالثة.';

  @override
  String get tutorialStep3Title => 'صغير، متوسط، كبير';

  @override
  String get tutorialStep3Body => 'ثلاثة في خط، تكبر بالترتيب، تفوز أيضًا.';

  @override
  String get tutorialStep4Title => 'الثلاثة في مربع واحد';

  @override
  String get tutorialStep4Body => 'ضع أحجامك الثلاثة داخل نفس المربع.';

  @override
  String get tutorialStep5Title => 'أوقف خصمك';

  @override
  String get tutorialStep5Body => 'الأحمر سيفوز في الدور القادم. أوقفه.';

  @override
  String get tutorialComplete => 'أنت جاهز للعب.';

  @override
  String get errorGeneric => 'حدث خطأ ما';

  @override
  String get errorNoConnection => 'لا يوجد اتصال';

  @override
  String get errorTryAgain => 'حاول مرة أخرى';
}
