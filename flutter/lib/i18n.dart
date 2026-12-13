/// WeerWi — Moteur d'internationalisation complet de l'interface (13 langues mondiales, 195 pays, 5 continents).
///
/// Dès que l'utilisateur active sa localisation ou sélectionne son pays, l'application bascule
/// automatiquement toute son interface, son calendrier, son Hadith, ses verdicts et ses notifications
/// dans la langue officielle du pays.

class UiLangOption {
  final String code;
  final String flag;
  final String nativeName;
  final String shortCode;
  final bool rtl;
  const UiLangOption(this.code, this.flag, this.nativeName, this.shortCode, {this.rtl = false});
}

const List<UiLangOption> kSupportedLanguages = [
  UiLangOption('fr', '🇫🇷', 'Français', 'FR'),
  UiLangOption('en', '🇬🇧', 'English', 'EN'),
  UiLangOption('ar', '🇸🇦', 'العربية', 'AR', rtl: true),
  UiLangOption('es', '🇪🇸', 'Español', 'ES'),
  UiLangOption('pt', '🇵🇹', 'Português', 'PT'),
  UiLangOption('de', '🇩🇪', 'Deutsch', 'DE'),
  UiLangOption('it', '🇮🇹', 'Italiano', 'IT'),
  UiLangOption('tr', '🇹🇷', 'Türkçe', 'TR'),
  UiLangOption('id', '🇮🇩', 'Bahasa Indonesia', 'ID'),
  UiLangOption('ru', '🇷🇺', 'Русский', 'RU'),
  UiLangOption('zh', '🇨🇳', '中文', 'ZH'),
  UiLangOption('ja', '🇯🇵', '日本語', 'JA'),
  UiLangOption('ko', '🇰🇷', '한국어', 'KO'),
];

bool isRtlLang(String lang) => const {'ar', 'ur', 'fa', 'he'}.contains(lang.toLowerCase());

const Map<String, String> kCountryNativeLang = {
  // Français
  'SN': 'fr', 'ML': 'fr', 'GN': 'fr', 'CI': 'fr', 'BF': 'fr', 'NE': 'fr', 'TG': 'fr', 'BJ': 'fr',
  'TD': 'fr', 'CM': 'fr', 'CF': 'fr', 'GA': 'fr', 'CG': 'fr', 'CD': 'fr', 'MG': 'fr', 'KM': 'fr',
  'DJ': 'fr', 'BI': 'fr', 'RW': 'fr', 'SC': 'fr', 'FR': 'fr', 'BE': 'fr', 'LU': 'fr', 'CH': 'fr',
  'MC': 'fr', 'HT': 'fr', 'VU': 'fr',
  // Arabe
  'SA': 'ar', 'AE': 'ar', 'QA': 'ar', 'KW': 'ar', 'BH': 'ar', 'OM': 'ar', 'YE': 'ar', 'JO': 'ar',
  'IQ': 'ar', 'SY': 'ar', 'LB': 'ar', 'PS': 'ar', 'EG': 'ar', 'SD': 'ar', 'LY': 'ar', 'TN': 'ar',
  'DZ': 'ar', 'MA': 'ar', 'MR': 'ar', 'SO': 'ar',
  // Espagnol
  'ES': 'es', 'MX': 'es', 'GT': 'es', 'HN': 'es', 'SV': 'es', 'NI': 'es', 'CR': 'es', 'PA': 'es',
  'CU': 'es', 'DO': 'es', 'CO': 'es', 'VE': 'es', 'EC': 'es', 'PE': 'es', 'BO': 'es', 'PY': 'es',
  'UY': 'es', 'AR': 'es', 'CL': 'es', 'GQ': 'es', 'AD': 'es',
  // Portugais
  'BR': 'pt', 'PT': 'pt', 'AO': 'pt', 'MZ': 'pt', 'CV': 'pt', 'GW': 'pt', 'ST': 'pt', 'TL': 'pt',
  // Allemand
  'DE': 'de', 'AT': 'de', 'LI': 'de',
  // Italien
  'IT': 'it', 'SM': 'it',
  // Turc
  'TR': 'tr', 'AZ': 'tr',
  // Indonésien / Malais
  'ID': 'id', 'MY': 'id', 'BN': 'id',
  // Russe
  'RU': 'ru', 'BY': 'ru', 'KZ': 'ru', 'KG': 'ru', 'TJ': 'ru', 'TM': 'ru', 'UZ': 'ru',
  // Chinois
  'CN': 'zh', 'TW': 'zh',
  // Japonais
  'JP': 'ja',
  // Coréen
  'KR': 'ko', 'KP': 'ko',
};

String nativeLangForCountry(String code) {
  return kCountryNativeLang[code.trim().toUpperCase()] ?? 'en';
}

String hadithTranslationForLang(String lang) {
  const map = {
    'fr': '« Jeûnez à sa vue et rompez le jeûne à sa vue. » — Hadith',
    'en': '“Fast when you see it, and break your fast when you see it.” — Hadith',
    'ar': 'رواه البخاري ومسلم — حديث شريف',
    'es': '«Ayunad al verlo y romped el ayuno al verlo.» — Hadiz',
    'pt': '«Jejuai ao vê-lo e quebrei o jejum ao vê-lo.» — Hadith',
    'de': '„Fastet bei seiner Sichtung und brecht das Fasten bei seiner Sichtung.“ — Hadith',
    'it': '«Digiunate alla sua visione e interrompete il digiuno alla sua visione.» — Hadith',
    'tr': '«Hilali görünce oruç tutun, tekrar görünce iftar edin.» — Hadis-i Şerif',
    'id': '“Berpuasalah karena melihat hilal dan berbukalah karena melihatnya.” — Hadis',
    'ru': '«Поститесь, увидев его, и разговляйтесь, увидев его.» — Хадис',
    'zh': '“见新月而斋，见新月而开斋。” — 圣训',
    'ja': '「新月を見て断食を始め、新月を見て断食を終えよ。」— ハディース',
    'ko': '“초승달을 보고 단식을 시작하고, 초승달을 보고 단식을 마치라.” — 하디스',
  };
  return map[lang] ?? map['en']!;
}

const Map<String, List<String>> kMonthsByLang = {
  'fr': ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'],
  'en': ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'],
  'ar': ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'],
  'es': ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'],
  'pt': ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'],
  'de': ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'],
  'it': ['gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno', 'luglio', 'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre'],
  'tr': ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'],
  'id': ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'],
  'ru': ['января', 'февраля', 'марта', 'апреля', 'мая', 'июня', 'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'],
  'zh': ['1月', '2月', '3月', '4月', '5月', '6月', '7月', '8月', '9月', '10月', '11月', '12月'],
  'ja': ['1月', '2月', '3月', '4月', '5月', '6月', '7月', '8月', '9月', '10月', '11月', '12月'],
  'ko': ['1월', '2월', '3월', '4월', '5월', '6월', '7월', '8월', '9월', '10월', '11월', '12월'],
};

const Map<String, List<String>> kDaysByLang = {
  'fr': ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'],
  'en': ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'],
  'ar': ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'],
  'es': ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'],
  'pt': ['segunda-feira', 'terça-feira', 'quarta-feira', 'quinta-feira', 'sexta-feira', 'sábado', 'domingo'],
  'de': ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'],
  'it': ['lunedì', 'martedì', 'mercoledì', 'giovedì', 'venerdì', 'sabato', 'domenica'],
  'tr': ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'],
  'id': ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'],
  'ru': ['Понедельник', 'Вторник', 'Среда', 'Четверг', 'Пятница', 'Суббота', 'Воскресенье'],
  'zh': ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'],
  'ja': ['月曜日', '火曜日', '水曜日', '木曜日', '金曜日', '土曜日', '日曜日'],
  'ko': ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'],
};

const Map<String, List<String>> kCalHeadersByLang = {
  'fr': ['LUN', 'MAR', 'MER', 'JEU', 'VEN', 'SAM', 'DIM'],
  'en': ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'],
  'ar': ['إث', 'ثل', 'أر', 'خم', 'جم', 'سب', 'أح'],
  'es': ['LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB', 'DOM'],
  'pt': ['SEG', 'TER', 'QUA', 'QUI', 'SEX', 'SÁB', 'DOM'],
  'de': ['MO', 'DI', 'MI', 'DO', 'FR', 'SA', 'SO'],
  'it': ['LUN', 'MAR', 'MER', 'GIO', 'VEN', 'SAB', 'DOM'],
  'tr': ['PZT', 'SAL', 'ÇAR', 'PER', 'CUM', 'CMT', 'PAZ'],
  'id': ['SEN', 'SEL', 'RAB', 'KAM', 'JUM', 'SAB', 'MIN'],
  'ru': ['ПН', 'ВТ', 'СР', 'ЧТ', 'ПТ', 'СБ', 'ВС'],
  'zh': ['一', '二', '三', '四', '五', '六', '日'],
  'ja': ['月', '火', '水', '木', '金', '土', '日'],
  'ko': ['월', '화', '수', '목', '금', '토', '일'],
};

List<String> calHeadersForLang(String lang) => kCalHeadersByLang[lang] ?? kCalHeadersByLang['en']!;

/// Dictionnaire compact orienté par clé anglaise -> {lang: traduction}
const Map<String, Map<String, String>> _kDict = {
  // Navigation & En-tête
  'Tonight': {'ar': 'الليلة', 'es': 'Esta noche', 'pt': 'Hoje à noite', 'de': 'Heute', 'it': 'Stasera', 'tr': 'Bu Gece', 'id': 'Malam Ini', 'ru': 'Сегодня', 'zh': '今晚', 'ja': '今夜', 'ko': '오늘 밤'},
  'Calendar': {'ar': 'التقويم', 'es': 'Calendario', 'pt': 'Calendário', 'de': 'Kalender', 'it': 'Calendario', 'tr': 'Takvim', 'id': 'Kalender', 'ru': 'Календарь', 'zh': '日历', 'ja': 'カレンダー', 'ko': '달력'},
  'Regions': {'ar': 'المناطق', 'es': 'Regiones', 'pt': 'Regiões', 'de': 'Regionen', 'it': 'Regioni', 'tr': 'Bölgeler', 'id': 'Wilayah', 'ru': 'Регионы', 'zh': '地区', 'ja': '地域', 'ko': '지역'},
  'Tonight • Observatory': {'ar': 'الليلة • المرصد', 'es': 'Esta noche • Observatorio', 'pt': 'Hoje • Observatório', 'de': 'Heute • Observatorium', 'it': 'Stasera • Osservatorio', 'tr': 'Bu Gece • Gözlemevi', 'id': 'Malam Ini • Observatorium', 'ru': 'Сегодня • Обсерватория', 'zh': '今晚 • 天文台', 'ja': '今夜 • 天文台', 'ko': '오늘 밤 • 천문대'},
  'Monthly Calendar': {'ar': 'التقويم الشهري', 'es': 'Calendario mensual', 'pt': 'Calendário mensal', 'de': 'Monatskalender', 'it': 'Calendario mensile', 'tr': 'Aylık Takvim', 'id': 'Kalender Bulanan', 'ru': 'Месячный календарь', 'zh': '月历', 'ja': '月間カレンダー', 'ko': '월간 달력'},
  'Sign In': {'ar': 'تسجيل الدخول', 'es': 'Iniciar sesión', 'pt': 'Entrar', 'de': 'Anmelden', 'it': 'Accedi', 'tr': 'Giriş Yap', 'id': 'Masuk', 'ru': 'Войти', 'zh': '登录', 'ja': 'ログイン', 'ko': '로그인'},
  'Create Account': {'ar': 'إنشاء حساب', 'es': 'Crear cuenta', 'pt': 'Criar conta', 'de': 'Konto erstellen', 'it': 'Crea account', 'tr': 'Hesap Oluştur', 'id': 'Buat Akun', 'ru': 'Регистрация', 'zh': '创建账户', 'ja': 'アカウント作成', 'ko': '계정 만들기'},
  'Select language': {'ar': 'اختر اللغة', 'es': 'Elegir idioma', 'pt': 'Escolher idioma', 'de': 'Sprache wählen', 'it': 'Scegli lingua', 'tr': 'Dil seçin', 'id': 'Pilih bahasa', 'ru': 'Выбрать язык', 'zh': '选择语言', 'ja': '言語を選択', 'ko': '언어 선택'},
  'Select Language': {'ar': 'اختر اللغة', 'es': 'Seleccionar idioma', 'pt': 'Selecionar idioma', 'de': 'Sprache wählen', 'it': 'Seleziona lingua', 'tr': 'Dil Seçin', 'id': 'Pilih Bahasa', 'ru': 'Выбор языка', 'zh': '选择语言', 'ja': '言語を選択', 'ko': '언어 선택'},
  'My Profile': {'ar': 'ملفي الشخصي', 'es': 'Mi perfil', 'pt': 'Meu perfil', 'de': 'Mein Profil', 'it': 'Il mio profilo', 'tr': 'Profilim', 'id': 'Profil Saya', 'ru': 'Мой профиль', 'zh': '我的资料', 'ja': 'プロフィール', 'ko': '내 프로필'},
  'Virtual Mobile Phone • WeerWi': {'ar': 'هاتف افتراضي • WeerWi', 'es': 'Teléfono virtual • WeerWi', 'pt': 'Celular virtual • WeerWi', 'de': 'Virtuelles Handy • WeerWi', 'it': 'Telefono virtuale • WeerWi', 'tr': 'Sanal Telefon • WeerWi', 'id': 'Ponsel Virtual • WeerWi', 'ru': 'Виртуальный телефон • WeerWi', 'zh': '虚拟手机 • WeerWi', 'ja': '仮想モバイル • WeerWi', 'ko': '가상 모바일 • WeerWi'},
  'Widescreen Observatory Mode': {'ar': 'وضع المرصد بشاشة كاملة', 'es': 'Modo Observatorio Pantalla Completa', 'pt': 'Modo Observatório Tela Cheia', 'de': 'Vollbild-Observatorium', 'it': 'Modalità Osservatorio Ampio', 'tr': 'Geniş Ekran Gözlemevi', 'id': 'Mode Observatorium Layar Penuh', 'ru': 'Полноэкранный режим', 'zh': '全屏天文台模式', 'ja': 'ワイド画面モード', 'ko': '와이드 천문대 모드'},
  'Full Screen': {'ar': 'ملء الشاشة', 'es': 'Pantalla completa', 'pt': 'Tela cheia', 'de': 'Vollbild', 'it': 'Schermo intero', 'tr': 'Tam Ekran', 'id': 'Layar Penuh', 'ru': 'На весь экран', 'zh': '全屏', 'ja': '全画面', 'ko': '전체 화면'},
  'Virtual Phone': {'ar': 'هاتف افتراضي', 'es': 'Teléfono virtual', 'pt': 'Celular virtual', 'de': 'Virtuelles Handy', 'it': 'Telefono virtuale', 'tr': 'Sanal Telefon', 'id': 'Ponsel Virtual', 'ru': 'Смартфон', 'zh': '虚拟手机', 'ja': '仮想スマホ', 'ko': '가상 폰'},
  'Scientific Lunar Crescent Observatory': {'ar': 'المرصد العلمي لرصد الهلال القمري', 'es': 'Observatorio Científico del Creciente Lunar', 'pt': 'Observatório Científico do Crescente Lunar', 'de': 'Wissenschaftliches Mondsichel-Observatorium', 'it': 'Osservatorio Scientifico della Falce Lunare', 'tr': 'Bilimsel Hilal Gözlemevi', 'id': 'Observatorium Ilmiah Rukyatul Hilal', 'ru': 'Научная обсерватория лунного серпа', 'zh': '科学新月天文台', 'ja': '科学的三日月天文台', 'ko': '과학 초승달 천문대'},

  // Connexion, Inscription, OTP & GPS
  'First Name': {'ar': 'الاسم الأول', 'es': 'Nombre', 'pt': 'Nome', 'de': 'Vorname', 'it': 'Nome', 'tr': 'Ad', 'id': 'Nama Depan', 'ru': 'Имя', 'zh': '名', 'ja': '名', 'ko': '이름'},
  'Last Name': {'ar': 'اسم العائلة', 'es': 'Apellido', 'pt': 'Sobrenome', 'de': 'Nachname', 'it': 'Cognome', 'tr': 'Soyad', 'id': 'Nama Belakang', 'ru': 'Фамилия', 'zh': '姓', 'ja': '姓', 'ko': '성'},
  'By Phone': {'ar': 'بالهاتف', 'es': 'Por teléfono', 'pt': 'Por telefone', 'de': 'Per Telefon', 'it': 'Per telefono', 'tr': 'Telefonla', 'id': 'Lewat Telepon', 'ru': 'По телефону', 'zh': '手机号', 'ja': '電話番号', 'ko': '전화번호'},
  'By Email': {'ar': 'بالبريد', 'es': 'Por correo', 'pt': 'Por e-mail', 'de': 'Per E-Mail', 'it': 'Per email', 'tr': 'E-posta ile', 'id': 'Lewat Email', 'ru': 'По эл. почте', 'zh': '邮箱', 'ja': 'メール', 'ko': '이메일'},
  'Email address (example@email.com)': {'ar': 'البريد الإلكتروني (example@email.com)', 'es': 'Correo electrónico (ejemplo@email.com)', 'pt': 'E-mail (exemplo@email.com)', 'de': 'E-Mail-Adresse (beispiel@email.com)', 'it': 'Indirizzo email (esempio@email.com)', 'tr': 'E-posta adresi (ornek@email.com)', 'id': 'Alamat email (contoh@email.com)', 'ru': 'Эл. почта (example@email.com)', 'zh': '电子邮箱 (example@email.com)', 'ja': 'メールアドレス (example@email.com)', 'ko': '이메일 주소 (example@email.com)'},
  'Create a password': {'ar': 'أنشئ كلمة مرور', 'es': 'Crea una contraseña', 'pt': 'Crie uma senha', 'de': 'Passwort erstellen', 'it': 'Crea una password', 'tr': 'Şifre oluştur', 'id': 'Buat kata sandi', 'ru': 'Придумайте пароль', 'zh': '创建密码', 'ja': 'パスワードを作成', 'ko': '비밀번호 생성'},
  'Password': {'ar': 'كلمة المرور', 'es': 'Contraseña', 'pt': 'Senha', 'de': 'Passwort', 'it': 'Password', 'tr': 'Şifre', 'id': 'Kata sandi', 'ru': 'Пароль', 'zh': '密码', 'ja': 'パスワード', 'ko': '비밀번호'},
  'Create Account & Receive Code': {'ar': 'إنشاء الحساب واستلام الرمز', 'es': 'Crear cuenta y recibir código', 'pt': 'Criar conta e receber código', 'de': 'Konto erstellen & Code erhalten', 'it': 'Crea account e ricevi codice', 'tr': 'Hesap Oluştur ve Kod Al', 'id': 'Buat Akun & Terima Kode', 'ru': 'Создать аккаунт и получить код', 'zh': '创建账户并接收验证码', 'ja': 'アカウント作成とコード受信', 'ko': '계정 만들기 및 코드 받기'},
  'OR': {'ar': 'أو', 'es': 'O', 'pt': 'OU', 'de': 'ODER', 'it': 'OPPURE', 'tr': 'VEYA', 'id': 'ATAU', 'ru': 'ИЛИ', 'zh': '或', 'ja': 'または', 'ko': '또는'},
  'Continue with Apple': {'ar': 'المتابعة باستخدام Apple', 'es': 'Continuar con Apple', 'pt': 'Continuar com a Apple', 'de': 'Mit Apple fortfahren', 'it': 'Continua con Apple', 'tr': 'Apple ile devam et', 'id': 'Lanjutkan dengan Apple', 'ru': 'Продолжить с Apple', 'zh': '通过 Apple 继续', 'ja': 'Appleで続ける', 'ko': 'Apple로 계속하기'},
  'Continue without creating an account': {'ar': 'المتابعة بدون إنشاء حساب', 'es': 'Continuar sin crear una cuenta', 'pt': 'Continuar sem criar uma conta', 'de': 'Ohne Konto fortfahren', 'it': 'Continua senza creare un account', 'tr': 'Hesap oluşturmadan devam et', 'id': 'Lanjutkan tanpa membuat akun', 'ru': 'Продолжить без регистрации', 'zh': '无需创建账户继续', 'ja': 'アカウントなしで続ける', 'ko': '계정 없이 계속하기'},
  'Allow Your Location': {'ar': 'السماح بتحديد موقعك', 'es': 'Permitir tu ubicación', 'pt': 'Permitir sua localização', 'de': 'Standort erlauben', 'it': 'Consenti posizione', 'tr': 'Konumunuza İzin Verin', 'id': 'Izinkan Lokasi Anda', 'ru': 'Разрешите доступ к геолокации', 'zh': '允许获取您的位置', 'ja': '位置情報の許可', 'ko': '위치 정보 허용'},
  'WeerWi uses your GPS position to automatically configure the lunar observatory for your locality and display only the regions of your country.': {
    'ar': 'يستخدم WeerWi موقعك الجغرافي لضبط المرصد القمري تلقائياً على مدينتك وعرض مناطق بلدك بلغتك.',
    'es': 'WeerWi usa tu posición GPS para configurar automáticamente el observatorio lunar en tu localidad y mostrar las regiones de tu país.',
    'pt': 'O WeerWi usa sua posição GPS para configurar automaticamente o observatório lunar na sua localidade e exibir as regiões do seu país.',
    'de': 'WeerWi nutzt Ihre GPS-Position, um das Mondobservatorium automatisch für Ihren Ort einzurichten und die Regionen Ihres Landes anzuzeigen.',
    'it': 'WeerWi utilizza la tua posizione GPS per configurare automaticamente l’osservatorio lunare e mostrare le regioni del tuo paese.',
    'tr': 'WeerWi, ay gözlemevini konumunuza göre otomatik ayarlamak ve ülkenizin bölgelerini göstermek için GPS konumunuzu kullanır.',
    'id': 'WeerWi menggunakan posisi GPS Anda untuk mengatur observatorium hilal secara otomatis sesuai lokasi dan wilayah negara Anda.',
    'ru': 'WeerWi использует вашу геолокацию для автоматической настройки обсерватории и отображения регионов вашей страны.',
    'zh': 'WeerWi 使用您的 GPS 位置自动配置本地新月天文台，并仅显示您所在国家的地区。',
    'ja': 'WeerWiはGPS位置情報を使用して、現在地に合わせて天文台と国の地域を自動設定します。',
    'ko': 'WeerWi는 GPS 위치를 사용하여 현재 지역에 맞게 천문대를 자동 설정하고 해당 국가의 지역을 표시합니다.',
  },
  'Detecting GPS location…': {'ar': 'جاري تحديد موقع GPS…', 'es': 'Detectando ubicación GPS…', 'pt': 'Detectando localização GPS…', 'de': 'GPS-Standort wird ermittelt…', 'it': 'Rilevamento GPS in corso…', 'tr': 'GPS konumu algılanıyor…', 'id': 'Mendeteksi lokasi GPS…', 'ru': 'Определение GPS…', 'zh': '正在定位 GPS…', 'ja': 'GPS位置を取得中…', 'ko': 'GPS 위치 감지 중…'},
  'Allow GPS Location': {'ar': 'السماح بموقع GPS', 'es': 'Permitir ubicación GPS', 'pt': 'Permitir localização GPS', 'de': 'GPS-Standort erlauben', 'it': 'Consenti posizione GPS', 'tr': 'GPS Konumuna İzin Ver', 'id': 'Izinkan Lokasi GPS', 'ru': 'Разрешить GPS', 'zh': '允许 GPS 定位', 'ja': 'GPS位置を許可', 'ko': 'GPS 위치 허용'},
  '← Back to Sign In': {'ar': '→ العودة لتسجيل الدخول', 'es': '← Volver a iniciar sesión', 'pt': '← Voltar ao login', 'de': '← Zurück zur Anmeldung', 'it': '← Torna all’accesso', 'tr': '← Giriş ekranına dön', 'id': '← Kembali ke Masuk', 'ru': '← Назад ко входу', 'zh': '← 返回登录', 'ja': '← ログインに戻る', 'ko': '← 로그인으로 돌아가기'},
  'WeerWi • Now': {'ar': 'WeerWi • الآن', 'es': 'WeerWi • Ahora', 'pt': 'WeerWi • Agora', 'de': 'WeerWi • Jetzt', 'it': 'WeerWi • Ora', 'tr': 'WeerWi • Şimdi', 'id': 'WeerWi • Sekarang', 'ru': 'WeerWi • Сейчас', 'zh': 'WeerWi • 刚刚', 'ja': 'WeerWi • たった今', 'ko': 'WeerWi • 지금'},

  // Barre régions, Recherche & Explorateur
  'REGIONS IN YOUR COUNTRY': {'ar': 'مناطق بلدك', 'es': 'REGIONES DE TU PAÍS', 'pt': 'REGIÕES DO SEU PAÍS', 'de': 'REGIONEN IHRES LANDES', 'it': 'REGIONI DEL TUO PAESE', 'tr': 'ÜLKENİZDEKİ BÖLGELER', 'id': 'WILAYAH DI NEGARA ANDA', 'ru': 'РЕГИОНЫ ВАШЕЙ СТРАНЫ', 'zh': '您所在国家的地区', 'ja': 'お住まいの国の地域', 'ko': '국가별 지역'},
  'Search any village, district, commune…': {'ar': 'ابحث عن قرية أو حي أو مدينة…', 'es': 'Buscar pueblo, barrio o municipio…', 'pt': 'Pesquisar vila, bairro ou município…', 'de': 'Dorf, Bezirk oder Gemeinde suchen…', 'it': 'Cerca villaggio, quartiere o comune…', 'tr': 'Köy, mahalle veya ilçe ara…', 'id': 'Cari desa, kecamatan, atau kota…', 'ru': 'Поиск города, района или села…', 'zh': '搜索村庄、街区或城市…', 'ja': '都市・地区・村を検索…', 'ko': '마을, 구역 또는 도시 검색…'},
  'Search any village, district or commune': {'ar': 'البحث عن قرية أو حي أو بلدية', 'es': 'Buscar pueblo, barrio o municipio', 'pt': 'Pesquisar vila, bairro ou município', 'de': 'Dorf, Bezirk oder Gemeinde suchen', 'it': 'Cerca villaggio, quartiere o comune', 'tr': 'Köy, mahalle veya ilçe ara', 'id': 'Cari desa, kelurahan, atau kota', 'ru': 'Поиск населённого пункта', 'zh': '搜索村庄、街区或城市', 'ja': '地域・市区町村を検索', 'ko': '마을, 구역 또는 도시 검색'},
  'Villages': {'ar': 'قرى وأحياء', 'es': 'Pueblos', 'pt': 'Vilas', 'de': 'Orte', 'it': 'Località', 'tr': 'Yerler', 'id': 'Desa', 'ru': 'Места', 'zh': '城镇', 'ja': '地域', 'ko': '지역'},
  'Districts': {'ar': 'أحياء', 'es': 'Barrios', 'pt': 'Bairros', 'de': 'Bezirke', 'it': 'Quartieri', 'tr': 'Mahalleler', 'id': 'Distrik', 'ru': 'Районы', 'zh': '街区', 'ja': '地区', 'ko': '구역'},
  'Communes': {'ar': 'بلديات', 'es': 'Municipios', 'pt': 'Municípios', 'de': 'Gemeinden', 'it': 'Comuni', 'tr': 'İlçeler', 'id': 'Kecamatan', 'ru': 'Округа', 'zh': '市镇', 'ja': '自治体', 'ko': '자치구'},
  'All': {'ar': 'الكل', 'es': 'Todos', 'pt': 'Todos', 'de': 'Alle', 'it': 'Tutti', 'tr': 'Tümü', 'id': 'Semua', 'ru': 'Все', 'zh': '全部', 'ja': 'すべて', 'ko': '전체'},
  'Check': {'ar': 'احسب', 'es': 'Calcular', 'pt': 'Calcular', 'de': 'Prüfen', 'it': 'Calcola', 'tr': 'Hesapla', 'id': 'Cek', 'ru': 'Проверить', 'zh': '计算', 'ja': '計算', 'ko': '확인'},
  'Open in Observatory': {'ar': 'فتح في المرصد', 'es': 'Abrir en el Observatorio', 'pt': 'Abrir no Observatório', 'de': 'Im Observatorium öffnen', 'it': 'Apri nell’Osservatorio', 'tr': 'Gözlemevinde Aç', 'id': 'Buka di Observatorium', 'ru': 'Открыть в обсерватории', 'zh': '在天文台中打开', 'ja': '天文台で開く', 'ko': '천문대에서 열기'},
  'No locality found for this search.': {'ar': 'لم يتم العثور على نتائج لهذا البحث.', 'es': 'No se encontró ninguna localidad.', 'pt': 'Nenhuma localidade encontrada.', 'de': 'Kein Ort gefunden.', 'it': 'Nessuna località trovata.', 'tr': 'Bu arama için yer bulunamadı.', 'id': 'Lokasi tidak ditemukan.', 'ru': 'Населённый пункт не найден.', 'zh': '未找到相关地点。', 'ja': '該当する地域が見つかりません。', 'ko': '검색 결과가 없습니다.'},
  'Discovering & calculating districts and villages live…': {'ar': 'جاري اكتشاف وحساب الأحياء والقرى مباشرة…', 'es': 'Descubriendo y calculando barrios y pueblos en directo…', 'pt': 'Descobrindo e calculando bairros e vilas ao vivo…', 'de': 'Bezirke und Orte werden live berechnet…', 'it': 'Ricerca e calcolo di quartieri e paesi in diretta…', 'tr': 'Mahalle ve köyler canlı hesaplanıyor…', 'id': 'Mencari & menghitung desa dan distrik langsung…', 'ru': 'Поиск и расчёт районов и сёл…', 'zh': '正在实时检索并计算地区与城镇…', 'ja': '地区・市区町村をリアルタイム計算中…', 'ko': '지역 및 마을 실시간 계산 중…'},
  'Filter a village, district or commune…': {'ar': 'تصفية قرية أو حي أو بلدية…', 'es': 'Filtrar pueblo, barrio o municipio…', 'pt': 'Filtrar vila, bairro ou município…', 'de': 'Ort oder Bezirk filtern…', 'it': 'Filtra villaggio o quartiere…', 'tr': 'Köy veya mahalle filtrele…', 'id': 'Filter desa atau distrik…', 'ru': 'Фильтр населённых пунктов…', 'zh': '筛选村庄或街区…', 'ja': '地域名で絞り込み…', 'ko': '마을 또는 구역 필터…'},
  'Search all villages nationwide': {'ar': 'البحث في جميع قرى البلد', 'es': 'Buscar todos los pueblos del país', 'pt': 'Pesquisar todas as vilas do país', 'de': 'Alle Orte landesweit suchen', 'it': 'Cerca tutti i paesi nel paese', 'tr': 'Ülke genelinde ara', 'id': 'Cari semua desa di seluruh negeri', 'ru': 'Поиск по всей стране', 'zh': '搜索全国所有城镇', 'ja': '全国の地域を検索', 'ko': '전국 모든 지역 검색'},
  'Villages & districts': {'ar': 'القرى والأحياء', 'es': 'Pueblos y barrios', 'pt': 'Vilas e bairros', 'de': 'Orte & Bezirke', 'it': 'Paesi e quartieri', 'tr': 'Köyler ve mahalleler', 'id': 'Desa & distrik', 'ru': 'Города и районы', 'zh': '城镇与街区', 'ja': '市区町村・地区', 'ko': '마을 및 구역'},

  // Profil & Modales
  'Connected Account': {'ar': 'الحساب المتصل', 'es': 'Cuenta conectada', 'pt': 'Conta conectada', 'de': 'Verbundenes Konto', 'it': 'Account connesso', 'tr': 'Bağlı Hesap', 'id': 'Akun Terhubung', 'ru': 'Аккаунт подключён', 'zh': '已登录账户', 'ja': 'ログイン中のアカウント', 'ko': '연결된 계정'},
  'GPS Zone': {'ar': 'منطقة GPS', 'es': 'Zona GPS', 'pt': 'Zona GPS', 'de': 'GPS-Zone', 'it': 'Zona GPS', 'tr': 'GPS Bölgesi', 'id': 'Zona GPS', 'ru': 'Зона GPS', 'zh': 'GPS 区域', 'ja': 'GPSエリア', 'ko': 'GPS 지역'},
  'Subscriber Push Notifications': {'ar': 'إشعارات المشتركين التلقائية', 'es': 'Notificaciones Push', 'pt': 'Notificações Push', 'de': 'Push-Benachrichtigungen', 'it': 'Notifiche Push', 'tr': 'Anlık Bildirimler', 'id': 'Notifikasi Push', 'ru': 'Push-уведомления', 'zh': '订阅推送通知', 'ja': 'プッシュ通知', 'ko': '구독자 푸시 알림'},
  'Global Top 5, Hilal, Weather, White Days': {'ar': 'أفضل 5 دول، الهلال، الطقس، الأيام البيض', 'es': 'Top 5 mundial, Hilal, Clima, Días Blancos', 'pt': 'Top 5 mundial, Hilal, Clima, Dias Brancos', 'de': 'Top 5 weltweit, Hilal, Wetter, Weiße Tage', 'it': 'Top 5 mondiale, Hilal, Meteo, Giorni Bianchi', 'tr': 'Dünya İlk 5, Hilal, Hava, Beyaz Günler', 'id': 'Top 5 Dunia, Hilal, Cuaca, Ayyamul Bidh', 'ru': 'Топ-5, Хиляль, Погода, Белые дни', 'zh': '全球前五、新月、天气、白日斋', 'ja': '世界トップ5・新月・天気・満月', 'ko': '글로벌 톱5, 초승달, 날씨, 보름달'},
  'Country Weather Alerts': {'ar': 'تنبيهات الطقس حسب البلد', 'es': 'Alertas Meteorológicas por País', 'pt': 'Alertas Meteorológicos por País', 'de': 'Wetterwarnungen nach Land', 'it': 'Allerte Meteo per Paese', 'tr': 'Ülkeye Göre Hava Uyarıları', 'id': 'Peringatan Cuaca Negara', 'ru': 'Погодные уведомления по стране', 'zh': '国家天气预警', 'ja': '国別気象アラート', 'ko': '국가별 기상 알림'},
  'Refresh GPS': {'ar': 'تحديث GPS', 'es': 'Actualizar GPS', 'pt': 'Atualizar GPS', 'de': 'GPS aktualisieren', 'it': 'Aggiorna GPS', 'tr': 'GPS Yenile', 'id': 'Perbarui GPS', 'ru': 'Обновить GPS', 'zh': '刷新 GPS', 'ja': 'GPS更新', 'ko': 'GPS 새로고침'},
  'PDF Bulletin': {'ar': 'نشرة PDF', 'es': 'Boletín PDF', 'pt': 'Boletim PDF', 'de': 'PDF-Bulletin', 'it': 'Bollettino PDF', 'tr': 'PDF Bülteni', 'id': 'Buletin PDF', 'ru': 'PDF-бюллетень', 'zh': 'PDF 公报', 'ja': 'PDFレポート', 'ko': 'PDF 보고서'},
  'Close': {'ar': 'إغلاق', 'es': 'Cerrar', 'pt': 'Fechar', 'de': 'Schließen', 'it': 'Chiudi', 'tr': 'Kapat', 'id': 'Tutup', 'ru': 'Закрыть', 'zh': '关闭', 'ja': '閉じる', 'ko': '닫기'},
  'Sign Out': {'ar': 'تسجيل الخروج', 'es': 'Cerrar sesión', 'pt': 'Sair', 'de': 'Abmelden', 'it': 'Disconnetti', 'tr': 'Çıkış Yap', 'id': 'Keluar', 'ru': 'Выйти', 'zh': '退出登录', 'ja': 'ログアウト', 'ko': '로그아웃'},
  'World': {'ar': 'العالم', 'es': 'Mundo', 'pt': 'Mundo', 'de': 'Welt', 'it': 'Mondo', 'tr': 'Dünya', 'id': 'Dunia', 'ru': 'Мир', 'zh': '全球', 'ja': '世界', 'ko': '전 세계'},
  'Africa': {'ar': 'أفريقيا', 'es': 'África', 'pt': 'África', 'de': 'Afrika', 'it': 'Africa', 'tr': 'Afrika', 'id': 'Afrika', 'ru': 'Африка', 'zh': '非洲', 'ja': 'アフリカ', 'ko': '아프리카'},
  'Asia': {'ar': 'آسيا', 'es': 'Asia', 'pt': 'Ásia', 'de': 'Asien', 'it': 'Asia', 'tr': 'Asya', 'id': 'Asia', 'ru': 'Азия', 'zh': '亚洲', 'ja': 'アジア', 'ko': '아시아'},
  'Americas': {'ar': 'الأمريكتان', 'es': 'América', 'pt': 'Américas', 'de': 'Amerika', 'it': 'Americhe', 'tr': 'Amerika', 'id': 'Amerika', 'ru': 'Америка', 'zh': '美洲', 'ja': 'アメリカ', 'ko': '아메리카'},
  'Oceania': {'ar': 'أوقيانوسيا', 'es': 'Oceanía', 'pt': 'Oceania', 'de': 'Ozeanien', 'it': 'Oceania', 'tr': 'Okyanusya', 'id': 'Oseania', 'ru': 'Океания', 'zh': '大洋洲', 'ja': 'オセアニア', 'ko': '오세아니아'},
  'Search country or dial code (+1, +44…)': {'ar': 'ابحث عن دولة أو رمز اتصال (+966، +1…)', 'es': 'Buscar país o código (+34, +52…)', 'pt': 'Pesquisar país ou código (+55, +351…)', 'de': 'Land oder Vorwahl suchen (+49, +1…)', 'it': 'Cerca paese o prefisso (+39, +1…)', 'tr': 'Ülke veya telefon kodu ara (+90…)', 'id': 'Cari negara atau kode (+62, +60…)', 'ru': 'Поиск страны или кода (+7…)', 'zh': '搜索国家或区号 (+86, +1…)', 'ja': '国名または国番号を検索 (+81…)', 'ko': '국가 또는 국가번호 검색 (+82…)'},

  // Onglet Ce soir (Observatoire)
  'Today': {'ar': 'اليوم', 'es': 'Hoy', 'pt': 'Hoje', 'de': 'Heute', 'it': 'Oggi', 'tr': 'Bugün', 'id': 'Hari Ini', 'ru': 'Сегодня', 'zh': '今天', 'ja': '今日', 'ko': '오늘'},
  'Scanning the sky…': {'ar': 'جاري مسح السماء…', 'es': 'Escaneando el cielo…', 'pt': 'Analisando o céu…', 'de': 'Himmel wird analysiert…', 'it': 'Analisi del cielo…', 'tr': 'Gökyüzü taranıyor…', 'id': 'Memindai langit…', 'ru': 'Сканирование неба…', 'zh': '正在扫描天空…', 'ja': '空を解析中…', 'ko': '하늘 분석 중…'},
  'ANALYZING': {'ar': 'جاري التحليل', 'es': 'ANALIZANDO', 'pt': 'ANALISANDO', 'de': 'ANALYSE', 'it': 'ANALISI', 'tr': 'ANALİZ EDİLİYOR', 'id': 'MENGANALISIS', 'ru': 'АНАЛИЗ', 'zh': '分析中', 'ja': '解析中', 'ko': '분석 중'},
  'TWILIGHT & NIGHT EPHEMERIS': {'ar': 'مواقيت الغروب والليل الفلكية', 'es': 'EFEMÉRIDES DEL CREPÚSCULO Y NOCHE', 'pt': 'EFEMÉRIDES DO CREPÚSCULO E NOITE', 'de': 'DÄMMERUNGS- & NACHT-EPHEMERIDEN', 'it': 'EFFEMERIDI DEL CREPUSCOLO E NOTTE', 'tr': 'ALACAKARANLIK VE GECE EFEMERİSİ', 'id': 'EFEMERIS SENJA & MALAM', 'ru': 'СУМЕРЕЧНЫЕ И НОЧНЫЕ ЭФЕМЕРИДЫ', 'zh': '黄昏与夜间星历', 'ja': '薄明・夜間の天体暦', 'ko': '황혼 및 야간 천체력'},
  'Sunset': {'ar': 'غروب الشمس', 'es': 'Atardecer', 'pt': 'Pôr do sol', 'de': 'Sonnenuntergang', 'it': 'Tramonto', 'tr': 'Gün Batımı', 'id': 'Matahari Terbenam', 'ru': 'Закат Солнца', 'zh': '日落', 'ja': '日没', 'ko': '일몰'},
  'Moonset': {'ar': 'غروب القمر', 'es': 'Ocaso lunar', 'pt': 'Pôr da Lua', 'de': 'Monduntergang', 'it': 'Tramonto Luna', 'tr': 'Ay Batımı', 'id': 'Bulan Terbenam', 'ru': 'Заход Луны', 'zh': '月落', 'ja': '月の入り', 'ko': '월몰'},
  'Moonrise': {'ar': 'شروق القمر', 'es': 'Salida lunar', 'pt': 'Nascer da Lua', 'de': 'Mondaufgang', 'it': 'Sorgere Luna', 'tr': 'Ay Doğumu', 'id': 'Bulan Terbit', 'ru': 'Восход Луны', 'zh': '月出', 'ja': '月の出', 'ko': '월출'},
  'Moonrise (Night)': {'ar': 'شروق القمر (ليلاً)', 'es': 'Salida lunar (Noche)', 'pt': 'Nascer da Lua (Noite)', 'de': 'Mondaufgang (Nacht)', 'it': 'Sorgere Luna (Notte)', 'tr': 'Ay Doğumu (Gece)', 'id': 'Bulan Terbit (Malam)', 'ru': 'Восход Луны (ночь)', 'zh': '月出（夜间）', 'ja': '月の出（夜）', 'ko': '월출 (야간)'},
  'Sunset-Moonset Lag': {'ar': 'مدة مكث الهلال', 'es': 'Retardo Sol-Luna', 'pt': 'Intervalo Sol-Lua', 'de': 'Mond-Verweilzeit', 'it': 'Ritardo Sole-Luna', 'tr': 'Ay Kalış Süresi', 'id': 'Lama Hilal (Lag)', 'ru': 'Задержка захода', 'zh': '日月落差', 'ja': '月没差（ラグ）', 'ko': '일몰-월몰 시차'},
  'Night Presence': {'ar': 'وجود القمر ليلاً', 'es': 'Presencia nocturna', 'pt': 'Presença noturna', 'de': 'Nachtpräsenz', 'it': 'Presenza notturna', 'tr': 'Gece Görünürlüğü', 'id': 'Kehadiran Malam', 'ru': 'Наличие ночью', 'zh': '夜间可见', 'ja': '夜間の出現', 'ko': '야간 출현'},
  'Present': {'ar': 'موجود', 'es': 'Presente', 'pt': 'Presente', 'de': 'Sichtbar', 'it': 'Presente', 'tr': 'Mevcut', 'id': 'Hadir', 'ru': 'Присутствует', 'zh': '可见', 'ja': 'あり', 'ko': '출현'},
  'Absent': {'ar': 'غائب', 'es': 'Ausente', 'pt': 'Ausente', 'de': 'Abwesend', 'it': 'Assente', 'tr': 'Yok', 'id': 'Tidak ada', 'ru': 'Отсутствует', 'zh': '不可见', 'ja': 'なし', 'ko': '미출현'},
  'At Sunset': {'ar': 'عند الغروب', 'es': 'Al atardecer', 'pt': 'Ao pôr do sol', 'de': 'Bei Sonnenuntergang', 'it': 'Al tramonto', 'tr': 'Gün batımında', 'id': 'Saat Maghrib', 'ru': 'На закате', 'zh': '日落时', 'ja': '日没時', 'ko': '일몰 시'},
  'Below horizon': {'ar': 'تحت الأفق', 'es': 'Bajo el horizonte', 'pt': 'Abaixo do horizonte', 'de': 'Unter Horizont', 'it': 'Sotto l’orizzonte', 'tr': 'Ufuk altında', 'id': 'Di bawah ufuk', 'ru': 'Ниже горизонта', 'zh': '地平线以下', 'ja': '地平線下', 'ko': '지평선 아래'},
  'below horizon': {'ar': 'تحت الأفق', 'es': 'bajo el horizonte', 'pt': 'abaixo do horizonte', 'de': 'unter Horizont', 'it': 'sotto l’orizzonte', 'tr': 'ufuk altında', 'id': 'di bawah ufuk', 'ru': 'ниже горизонта', 'zh': '地平线以下', 'ja': '地平線下', 'ko': '지평선 아래'},
  'INSTRUMENTS AT SUNSET • NASA JPL DE421': {'ar': 'قياسات الغروب • NASA JPL DE421', 'es': 'INSTRUMENTOS AL ATARDECER • NASA JPL DE421', 'pt': 'INSTRUMENTOS AO PÔR DO SOL • NASA JPL DE421', 'de': 'INSTRUMENTE BEI SONNENUNTERGANG • NASA DE421', 'it': 'STRUMENTI AL TRAMONTO • NASA JPL DE421', 'tr': 'GÜN BATIMI ÖLÇÜMLERİ • NASA JPL DE421', 'id': 'INSTRUMEN SAAT MAGHRIB • NASA JPL DE421', 'ru': 'ПРИБОРЫ НА ЗАКАТЕ • NASA JPL DE421', 'zh': '日落天文仪表 • NASA JPL DE421', 'ja': '日没時の天文計測 • NASA JPL DE421', 'ko': '일몰 천문 계측 • NASA JPL DE421'},
  'SIGHTING COMPASS & ATMOSPHERIC TURBULENCE': {'ar': 'بوصلة الرصد والاضطراب الجوي', 'es': 'BRÚJULA DE OBSERVACIÓN Y TURBULENCIA', 'pt': 'BÚSSOLA DE OBSERVAÇÃO E TURBULÊNCIA', 'de': 'SICHTUNGSKOMPASS & TURBULENZ', 'it': 'BUSSOLA DI OSSERVAZIONE E TURBOLENZA', 'tr': 'GÖZLEM PUSULASI VE ATMOSFER', 'id': 'KOMPAS RUKYAT & TURBULENSI UDARA', 'ru': 'КОМПАС НАБЛЮДЕНИЯ И ТУРБУЛЕНТНОСТЬ', 'zh': '观测罗盘与大气湍流', 'ja': '観測コンパス・大気乱流', 'ko': '관측 나침반 및 대기 난류'},
  'Moon Direction': {'ar': 'اتجاه القمر', 'es': 'Dirección lunar', 'pt': 'Direção da Lua', 'de': 'Mondrichtung', 'it': 'Direzione Luna', 'tr': 'Ay Yönü', 'id': 'Arah Bulan', 'ru': 'Направление Луны', 'zh': '月亮方位', 'ja': '月の方角', 'ko': '달의 방향'},
  'Altitude above horizon': {'ar': 'الارتفاع فوق الأفق', 'es': 'Altura sobre el horizonte', 'pt': 'Altura acima do horizonte', 'de': 'Höhe über Horizont', 'it': 'Altezza sull’orizzonte', 'tr': 'Ufuk Yüksekliği', 'id': 'Tinggi di atas ufuk', 'ru': 'Высота над горизонтом', 'zh': '地平高度', 'ja': '地平高度', 'ko': '지평선 고도'},
  'OBSERVATORY SCIENTIFIC DIAGNOSTIC': {'ar': 'التشخيص العلمي للمرصد', 'es': 'DIAGNÓSTICO CIENTÍFICO DEL OBSERVATORIO', 'pt': 'DIAGNÓSTICO CIENTÍFICO DO OBSERVATÓRIO', 'de': 'WISSENSCHAFTLICHE DIAGNOSE', 'it': 'DIAGNOSTICA SCIENTIFICA', 'tr': 'BİLİMSEL GÖZLEMEVİ ANALİZİ', 'id': 'DIAGNOSTIK ILMIAH OBSERVATORIUM', 'ru': 'НАУЧНАЯ ДИАГНОСТИКА ОБСЕРВАТОРИИ', 'zh': '天文台科学诊断', 'ja': '天文台科学診断', 'ko': '천문대 과학 진단'},
  'SCIENTIFIC CRITERIA (YALLOP 1997 & ODEH 2004)': {'ar': 'المعايير العلمية (يالوب 1997 وعودة 2004)', 'es': 'CRITERIOS CIENTÍFICOS (YALLOP 1997 Y ODEH 2004)', 'pt': 'CRITÉRIOS CIENTÍFICOS (YALLOP 1997 E ODEH 2004)', 'de': 'WISSENSCHAFTLICHE KRITERIEN (YALLOP & ODEH)', 'it': 'CRITERI SCIENTIFICI (YALLOP 1997 E ODEH 2004)', 'tr': 'BİLİMSEL KRİTERLER (YALLOP & ODEH)', 'id': 'KRITERIA ILMIAH (YALLOP 1997 & ODEH 2004)', 'ru': 'НАУЧНЫЕ КРИТЕРИИ (ЯЛЛОП И ОДЕХ)', 'zh': '科学判据（Yallop 1997 与 Odeh 2004）', 'ja': '科学基準（ヤロップ 1997 & オデ 2004）', 'ko': '과학적 기준 (Yallop 1997 & Odeh 2004)'},
  'CONJUNCTIONS & LUNAR MONTH CONTEXT': {'ar': 'الاقتران الفلكي وسياق الشهر القمري', 'es': 'CONJUNCIONES Y CONTEXTO DEL MES LUNAR', 'pt': 'CONJUNÇÕES E CONTEXTO DO MÊS LUNAR', 'de': 'KONJUNKTIONEN & MONDMONAT', 'it': 'CONGIUNZIONI E MESE LUNARE', 'tr': 'KAVUŞUMLAR VE HİCRİ AY', 'id': 'IJTIMAK & KONTEKS BULAN HIJRIAH', 'ru': 'НОВОЛУНИЯ И ЛУННЫЙ МЕСЯЦ', 'zh': '朔月合朔与阴历月份', 'ja': '新月（合）と太陰暦', 'ko': '합삭 및 음력 월 정보'},
  'Last conjunction': {'ar': 'آخر اقتران', 'es': 'Última conjunción', 'pt': 'Última conjunção', 'de': 'Letzte Konjunktion', 'it': 'Ultima congiunzione', 'tr': 'Son kavuşum', 'id': 'Ijtimak terakhir', 'ru': 'Прошлое новолуние', 'zh': '上次合朔', 'ja': '前回の新月', 'ko': '지난 합삭'},
  'Next conjunction': {'ar': 'الاقتران القادم', 'es': 'Próxima conjunción', 'pt': 'Próxima conjunção', 'de': 'Nächste Konjunktion', 'it': 'Prossima congiunzione', 'tr': 'Sonraki kavuşum', 'id': 'Ijtimak berikutnya', 'ru': 'Следующее новолуние', 'zh': '下次合朔', 'ja': '次回の新月', 'ko': '다음 합삭'},
  'ELONGATION': {'ar': 'الاستطالة', 'es': 'ELONGACIÓN', 'pt': 'ELONGAÇÃO', 'de': 'ELONGATION', 'it': 'ELONGAZIONE', 'tr': 'ELONGASYON', 'id': 'ELONGASI', 'ru': 'ЭЛОНГАЦИЯ', 'zh': '距角', 'ja': '離角', 'ko': '이각'},
  'ALTITUDE': {'ar': 'الارتفاع', 'es': 'ALTURA', 'pt': 'ALTITUDE', 'de': 'HÖHE', 'it': 'ALTEZZA', 'tr': 'YÜKSEKLİK', 'id': 'TINGGI', 'ru': 'ВЫСОТА', 'zh': '高度', 'ja': '高度', 'ko': '고도'},
  'EXACT AGE': {'ar': 'عمر الهلال', 'es': 'EDAD EXACTA', 'pt': 'IDADE EXATA', 'de': 'GENAUES ALTER', 'it': 'ETÀ ESATTA', 'tr': 'KESİN YAŞ', 'id': 'UMUR HILAL', 'ru': 'ТОЧНЫЙ ВОЗРАСТ', 'zh': '月龄', 'ja': '月齢', 'ko': '월령'},
  'CLOUDS': {'ar': 'الغيوم', 'es': 'NUBES', 'pt': 'NUVENS', 'de': 'WOLKEN', 'it': 'NUVOLE', 'tr': 'BULUT', 'id': 'AWAN', 'ru': 'ОБЛАКА', 'zh': '云量', 'ja': '雲量', 'ko': '구름'},
  'days': {'ar': 'أيام', 'es': 'días', 'pt': 'dias', 'de': 'Tage', 'it': 'giorni', 'tr': 'gün', 'id': 'hari', 'ru': 'дн.', 'zh': '天', 'ja': '日', 'ko': '일'},
  'degrees': {'ar': 'درجة', 'es': 'grados', 'pt': 'graus', 'de': 'Grad', 'it': 'gradi', 'tr': 'derece', 'id': 'derajat', 'ru': 'град.', 'zh': '度', 'ja': '度', 'ko': '도'},
  'Best time': {'ar': 'أفضل وقت', 'es': 'Mejor hora', 'pt': 'Melhor hora', 'de': 'Beste Zeit', 'it': 'Ora migliore', 'tr': 'En iyi zaman', 'id': 'Waktu terbaik', 'ru': 'Лучшее время', 'zh': '最佳时间', 'ja': '最適時刻', 'ko': '최적 시각'},
  'Width': {'ar': 'العرض', 'es': 'Ancho', 'pt': 'Largura', 'de': 'Breite', 'it': 'Larghezza', 'tr': 'Genişlik', 'id': 'Lebar', 'ru': 'Ширина', 'zh': '宽度', 'ja': '幅', 'ko': '폭'},
  'Odeh Criterion (2004)': {'ar': 'معيار عودة (2004)', 'es': 'Criterio de Odeh (2004)', 'pt': 'Critério de Odeh (2004)', 'de': 'Odeh-Kriterium (2004)', 'it': 'Criterio di Odeh (2004)', 'tr': 'Odeh Kriteri (2004)', 'id': 'Kriteria Odeh (2004)', 'ru': 'Критерий Одеха (2004)', 'zh': 'Odeh 判据 (2004)', 'ja': 'オデ基準 (2004)', 'ko': 'Odeh 기준 (2004)'},
  'Yallop Criterion (1997)': {'ar': 'معيار يالوب (1997)', 'es': 'Criterio de Yallop (1997)', 'pt': 'Critério de Yallop (1997)', 'de': 'Yallop-Kriterium (1997)', 'it': 'Criterio di Yallop (1997)', 'tr': 'Yallop Kriteri (1997)', 'id': 'Kriteria Yallop (1997)', 'ru': 'Критерий Яллопа (1997)', 'zh': 'Yallop 判据 (1997)', 'ja': 'ヤロップ基準 (1997)', 'ko': 'Yallop 기준 (1997)'},
  'Crescent geometrically impossible tonight.': {'ar': 'رؤية الهلال مستحيلة هندسياً الليلة.', 'es': 'Creciente geométricamente imposible esta noche.', 'pt': 'Crescente geometricamente impossível hoje.', 'de': 'Mondsichel heute geometrisch unmöglich.', 'it': 'Falce geometricamente impossibile stasera.', 'tr': 'Bu gece hilal geometrik olarak imkansız.', 'id': 'Hilal secara geometris tidak mungkin malam ini.', 'ru': 'Серп геометрически невозможен сегодня.', 'zh': '今晚几何上无法观测新月。', 'ja': '今夜は幾何学的に新月観測不可。', 'ko': '오늘 밤 초승달 관측은 기하학적으로 불가능합니다.'},

  // Calendrier
  'Night presence & phases': {'ar': 'وجود القمر وأطواره الليلية', 'es': 'Presencia nocturna y fases', 'pt': 'Presença noturna e fases', 'de': 'Nachtpräsenz & Mondphasen', 'it': 'Presenza notturna e fasi', 'tr': 'Gece görünürlüğü ve evreler', 'id': 'Kehadiran malam & fase', 'ru': 'Присутствие ночью и фазы', 'zh': '夜间出现与月相', 'ja': '夜間の出現と月相', 'ko': '야간 출현 및 위상'},
  'EXACT LUNAR PHASE TIMES THIS MONTH': {'ar': 'أوقات أطوار القمر الدقيقة هذا الشهر', 'es': 'HORAS EXACTAS DE FASES LUNARES', 'pt': 'HORÁRIOS EXATOS DAS FASES LUNARES', 'de': 'EXAKTE MONDPHASEN DIESEN MONAT', 'it': 'ORARI ESATTI DELLE FASI LUNARI', 'tr': 'BU AYKİ KESİN AY EVRELERİ', 'id': 'WAKTU PASTI FASE BULAN BULAN INI', 'ru': 'ТОЧНОЕ ВРЕМЯ ФАЗ ЛУНЫ В ЭТОМ МЕСЯЦЕ', 'zh': '本月精确月相时刻', 'ja': '今月の正確な月相時刻', 'ko': '이달의 정확한 달 위상 시각'},
  'Green dot: Moon present at night': {'ar': 'نقطة خضراء: القمر حاضر ليلاً', 'es': 'Punto verde: Luna presente de noche', 'pt': 'Ponto verde: Lua presente à noite', 'de': 'Grüner Punkt: Mond nachts sichtbar', 'it': 'Punto verde: Luna presente di notte', 'tr': 'Yeşil nokta: Ay gece görünür', 'id': 'Titik hijau: Bulan tampak malam', 'ru': 'Зелёная точка: Луна видна ночью', 'zh': '绿点：夜间有月亮', 'ja': '緑点：夜間に月あり', 'ko': '녹색 점: 야간 달 출현'},
  'Gold border: Hilal evening': {'ar': 'إطار ذهبي: أمسية تحري الهلال', 'es': 'Borde dorado: noche de Hilal', 'pt': 'Borda dourada: noite do Hilal', 'de': 'Goldrand: Hilal-Abend', 'it': 'Bordo oro: sera di Hilal', 'tr': 'Altın çerçeve: Hilal akşamı', 'id': 'Bingkai emas: malam Hilal', 'ru': 'Золотая рамка: вечер Хиляль', 'zh': '金框：新月观测夜', 'ja': '金枠：新月観測の夜', 'ko': '금색 테두리: 초승달 관측 밤'},
  'Present tonight': {'ar': 'موجود الليلة', 'es': 'Presente esta noche', 'pt': 'Presente hoje', 'de': 'Heute sichtbar', 'it': 'Presente stasera', 'tr': 'Bu gece mevcut', 'id': 'Hadir malam ini', 'ru': 'Видна сегодня', 'zh': '今晚可见', 'ja': '今夜あり', 'ko': '오늘 밤 출현'},
  'Absent tonight': {'ar': 'غائب الليلة', 'es': 'Ausente esta noche', 'pt': 'Ausente hoje', 'de': 'Heute abwesend', 'it': 'Assente stasera', 'tr': 'Bu gece yok', 'id': 'Absen malam ini', 'ru': 'Нет сегодня', 'zh': '今晚不可见', 'ja': '今夜なし', 'ko': '오늘 밤 미출현'},
  'Inspect this evening in Observatory': {'ar': 'معاينة هذه الأمسية في المرصد', 'es': 'Ver esta noche en el Observatorio', 'pt': 'Inspecionar esta noite no Observatório', 'de': 'Diesen Abend im Observatorium prüfen', 'it': 'Osserva questa sera nell’Osservatorio', 'tr': 'Bu akşamı Gözlemevinde incele', 'id': 'Lihat malam ini di Observatorium', 'ru': 'Открыть этот вечер в обсерватории', 'zh': '在天文台中查看此夜', 'ja': 'この夜を天文台で確認', 'ko': '천문대에서 이 밤 보기'},
  'Altitude': {'ar': 'الارتفاع', 'es': 'Altura', 'pt': 'Altitude', 'de': 'Höhe', 'it': 'Altezza', 'tr': 'Yükseklik', 'id': 'Tinggi', 'ru': 'Высота', 'zh': '高度', 'ja': '高度', 'ko': '고도'},

  // Ramadan & Top 5 & Régions
  'Shawwal (Eid al-Fitr)': {'ar': 'شوال (عيد الفطر)', 'es': 'Shawwal (Eid al-Fitr)', 'pt': 'Shawwal (Eid al-Fitr)', 'de': 'Schawwal (Zuckerfest)', 'it': 'Shawwal (Eid al-Fitr)', 'tr': 'Şevval (Ramazan Bayramı)', 'id': 'Syawal (Idul Fitri)', 'ru': 'Шавваль (Ураза-байрам)', 'zh': '闪瓦鲁月（开斋节）', 'ja': 'シャッワール（断食明け祭）', 'ko': '샤왈 (이드 알피트르)'},
  'Dhu al-Hijjah (Eid al-Adha)': {'ar': 'ذو الحجة (عيد الأضحى)', 'es': 'Dhu al-Hijjah (Eid al-Adha)', 'pt': 'Dhu al-Hijjah (Eid al-Adha)', 'de': 'Dhul-Hiddscha (Opferfest)', 'it': 'Dhu al-Hijjah (Eid al-Adha)', 'tr': 'Zilhicce (Kurban Bayramı)', 'id': 'Dzulhijjah (Idul Adha)', 'ru': 'Зуль-хиджа (Курбан-байрам)', 'zh': '都尔黑哲月（古尔邦节）', 'ja': 'ズー・アルヒッジャ（犠牲祭）', 'ko': '둘 히자 (이드 알아드하)'},
  'Next Hilal': {'ar': 'الهلال القادم', 'es': 'Próximo Hilal', 'pt': 'Próximo Hilal', 'de': 'Nächster Hilal', 'it': 'Prossimo Hilal', 'tr': 'Sonraki Hilal', 'id': 'Hilal Berikutnya', 'ru': 'Следующий Хиляль', 'zh': '下一次新月', 'ja': '次の新月', 'ko': '다음 초승달'},
  'TOP 5 MOST FAVORABLE COUNTRIES WORLDWIDE • 5 CONTINENTS': {'ar': 'أفضل 5 دول في العالم لرؤية الهلال • 5 قارات', 'es': 'TOP 5 PAÍSES MÁS FAVORABLES DEL MUNDO • 5 CONTINENTES', 'pt': 'TOP 5 PAÍSES MAIS FAVORÁVEIS DO MUNDO • 5 CONTINENTES', 'de': 'TOP 5 GÜNSTIGSTE LÄNDER WELTWEIT • 5 KONTINENTE', 'it': 'TOP 5 PAESI PIÙ FAVOREVOLI AL MONDO • 5 CONTINENTI', 'tr': 'DÜNYADA EN UYGUN 5 ÜLKE • 5 KITA', 'id': '5 NEGARA TERBAIK DI DUNIA • 5 BENUA', 'ru': 'ТОП-5 ЛУЧШИХ СТРАН МИРА • 5 КОНТИНЕНТОВ', 'zh': '全球最适宜观测前5国家 • 五大洲', 'ja': '世界最良観測トップ5カ国 • 5大陸', 'ko': '전 세계 최적 관측 상위 5개국 • 5대륙'},
  'Night': {'ar': 'ليلة', 'es': 'Noche', 'pt': 'Noite', 'de': 'Abend', 'it': 'Sera', 'tr': 'Akşam', 'id': 'Malam', 'ru': 'Вечер', 'zh': '第', 'ja': '夜', 'ko': '밤'},
  'START OF': {'ar': 'بداية', 'es': 'INICIO DE', 'pt': 'INÍCIO DE', 'de': 'BEGINN VON', 'it': 'INIZIO DI', 'tr': 'BAŞLANGICI', 'id': 'AWAL', 'ru': 'НАЧАЛО', 'zh': '开始日期', 'ja': '開始日', 'ko': '시작'},
  'Exact Conjunction (New Moon)': {'ar': 'الاقتران الفلكي الدقيق (المحاق)', 'es': 'Conjunción exacta (Luna nueva)', 'pt': 'Conjunção exata (Lua nova)', 'de': 'Exakte Konjunktion (Neumond)', 'it': 'Congiunzione esatta (Luna nuova)', 'tr': 'Kesin Kavuşum (Yeni Ay)', 'id': 'Ijtimak Tepat (Bulan Baru)', 'ru': 'Точное новолуние', 'zh': '精确合朔（新月）', 'ja': '正確な新月（合）', 'ko': '정확한 합삭 (신월)'},
  'Evening of': {'ar': 'مساء', 'es': 'Noche del', 'pt': 'Noite de', 'de': 'Abend des', 'it': 'Sera del', 'tr': 'Akşamı:', 'id': 'Malam', 'ru': 'Вечер', 'zh': '傍晚', 'ja': '夕方', 'ko': '저녁'},
  'Sun': {'ar': 'الشمس', 'es': 'Sol', 'pt': 'Sol', 'de': 'Sonne', 'it': 'Sole', 'tr': 'Güneş', 'id': 'Matahari', 'ru': 'Солнце', 'zh': '日落', 'ja': '太陽', 'ko': '태양'},
  'Moon': {'ar': 'القمر', 'es': 'Luna', 'pt': 'Lua', 'de': 'Mond', 'it': 'Luna', 'tr': 'Ay', 'id': 'Bulan', 'ru': 'Луна', 'zh': '月落', 'ja': '月', 'ko': '달'},
  'Age': {'ar': 'العمر', 'es': 'Edad', 'pt': 'Idade', 'de': 'Alter', 'it': 'Età', 'tr': 'Yaş', 'id': 'Umur', 'ru': 'Возраст', 'zh': '月龄', 'ja': '月齢', 'ko': '월령'},
  'NATIONAL SUMMARY • CITIES OF': {'ar': 'الملخص الوطني • مدن', 'es': 'RESUMEN NACIONAL • CIUDADES DE', 'pt': 'RESUMO NACIONAL • CIDADES DE', 'de': 'NATIONALE ÜBERSICHT • STÄDTE IN', 'it': 'RIEPILOGO NAZIONALE • CITTÀ DI', 'tr': 'ULUSAL ÖZET • ŞEHİRLER:', 'id': 'RINGKASAN NASIONAL • KOTA DI', 'ru': 'НАЦИОНАЛЬНАЯ СВОДКА • ГОРОДА', 'zh': '全国汇总 • 城市', 'ja': '国内サマリー • 都市', 'ko': '국가별 요약 • 도시'},
  '1st day': {'ar': 'اليوم الأول', 'es': '1er día', 'pt': '1º dia', 'de': '1. Tag', 'it': '1º giorno', 'tr': '1. gün', 'id': 'Hari ke-1', 'ru': '1-й день', 'zh': '首日', 'ja': '初日', 'ko': '첫날'},
  'REGIONAL OBSERVATORY': {'ar': 'المرصد الإقليمي', 'es': 'OBSERVATORIO REGIONAL', 'pt': 'OBSERVATÓRIO REGIONAL', 'de': 'REGIONALES OBSERVATORIUM', 'it': 'OSSERVATORIO REGIONALE', 'tr': 'BÖLGESEL GÖZLEMEVİ', 'id': 'OBSERVATORIUM WILAYAH', 'ru': 'РЕГИОНАЛЬНАЯ ОБСЕРВАТОРИЯ', 'zh': '地区天文台', 'ja': '地域天文台', 'ko': '지역 천문대'},
  'Evening after conjunction:': {'ar': 'الأمسية بعد الاقتران:', 'es': 'Noche tras la conjunción:', 'pt': 'Noite após a conjunção:', 'de': 'Abend nach Konjunktion:', 'it': 'Sera dopo la congiunzione:', 'tr': 'Kavuşum sonrası akşam:', 'id': 'Malam setelah ijtimak:', 'ru': 'Вечер после новолуния:', 'zh': '合朔后傍晚：', 'ja': '新月後の夕方：', 'ko': '합삭 이후 저녁:'},
  'ASTRONOMICAL GOLDEN RULE & SENTINEL POINT': {'ar': 'القاعدة الذهبية الفلكية ونقطة الرصد المثلى', 'es': 'REGLA DE ORO ASTRONÓMICA Y PUNTO CENTINELA', 'pt': 'REGRA DE OURO ASTRONÔMICA E PONTO SENTINELA', 'de': 'ASTRONOMISCHE GOLDENE REGEL & BESTPUNKT', 'it': 'REGOLA D’ORO ASTRONOMICA E PUNTO SENTINELLA', 'tr': 'ASTRONOMİK ALTIN KURAL VE EN İYİ NOKTA', 'id': 'ATURAN EMAS ASTRONOMI & TITIK PANTAU', 'ru': 'ЗОЛОТОЕ ПРАВИЛО И ЛУЧШАЯ ТОЧКА', 'zh': '天文学黄金法则与最佳观测点', 'ja': '天文学の黄金律と最良観測点', 'ko': '천문 황금 법칙 및 최적 관측점'},
  'Target month': {'ar': 'الشهر المستهدف', 'es': 'Mes objetivo', 'pt': 'Mês alvo', 'de': 'Zielmonat', 'it': 'Mese target', 'tr': 'Hedef ay', 'id': 'Bulan target', 'ru': 'Целевой месяц', 'zh': '目标月份', 'ja': '対象月', 'ko': '대상 월'},
  'Conjunction': {'ar': 'الاقتران', 'es': 'Conjunción', 'pt': 'Conjunção', 'de': 'Konjunktion', 'it': 'Congiunzione', 'tr': 'Kavuşum', 'id': 'Ijtimak', 'ru': 'Новолуние', 'zh': '合朔', 'ja': '新月（合）', 'ko': '합삭'},
  'Naked eye': {'ar': 'بالعين المجردة', 'es': 'A simple vista', 'pt': 'A olho nu', 'de': 'Bloßes Auge', 'it': 'A occhio nudo', 'tr': 'Çıplak göz', 'id': 'Mata telanjang', 'ru': 'Невоор. глаз', 'zh': '肉眼可见', 'ja': '肉眼', 'ko': '육안'},
  'Binoculars / Naked eye possible': {'ar': 'بالمنظار / بالعين ممكن', 'es': 'Binoculares / ojo posible', 'pt': 'Binóculos / olho nu possível', 'de': 'Fernglas / Auge möglich', 'it': 'Binocolo / occhio possibile', 'tr': 'Dürbün / çıplak göz olası', 'id': 'Teropong / mata mungkin', 'ru': 'Бинокль / глаз возможно', 'zh': '双筒望远镜 / 肉眼可能', 'ja': '双眼鏡・肉眼可能', 'ko': '쌍안경 / 육안 가능'},
  'Instruments only': {'ar': 'بالتلسكوب فقط', 'es': 'Solo instrumentos', 'pt': 'Apenas instrumentos', 'de': 'Nur Teleskop', 'it': 'Solo strumenti', 'tr': 'Yalnızca teleskop', 'id': 'Hanya teleskop', 'ru': 'Только оптика', 'zh': '仅望远镜', 'ja': '望遠鏡のみ', 'ko': '망원경만 가능'},
  'REGIONS, DEPARTMENTS & VILLAGES': {'ar': 'المناطق والمحافظات والقرى', 'es': 'REGIONES, DEPARTAMENTOS Y PUEBLOS', 'pt': 'REGIÕES, DEPARTAMENTOS E VILAS', 'de': 'REGIONEN, BEZIRKE & ORTE', 'it': 'REGIONI, DIPARTIMENTI E PAESI', 'tr': 'BÖLGELER, İLÇELER VE KÖYLER', 'id': 'WILAYAH, DISTRIK & DESA', 'ru': 'РЕГИОНЫ, РАЙОНЫ И ГОРОДА', 'zh': '地区、行政区与城镇', 'ja': '地域・市区町村', 'ko': '지역, 구역 및 마을'},
  'Best point': {'ar': 'أفضل موقع', 'es': 'Mejor punto', 'pt': 'Melhor ponto', 'de': 'Bester Ort', 'it': 'Miglior punto', 'tr': 'En iyi nokta', 'id': 'Titik terbaik', 'ru': 'Лучшая точка', 'zh': '最佳点', 'ja': '最良地点', 'ko': '최적 지점'},
  'National Astronomical Observatory': {'ar': 'المرصد الفلكي الوطني', 'es': 'Observatorio Astronómico Nacional', 'pt': 'Observatório Astronômico Nacional', 'de': 'Nationales Astronomisches Observatorium', 'it': 'Osservatorio Astronomico Nazionale', 'tr': 'Ulusal Astronomi Gözlemevi', 'id': 'Observatorium Astronomi Nasional', 'ru': 'Национальная астрономическая обсерватория', 'zh': '国家天文观测台', 'ja': '国立天文観測所', 'ko': '국립 천문대'},
  'LIVE LOCAL WEATHER': {'ar': 'الطقس المحلي المباشر', 'es': 'CLIMA LOCAL EN DIRECTO', 'pt': 'CLIMA LOCAL AO VIVO', 'de': 'LIVE-WETTER VOR ORT', 'it': 'METEO LOCALE IN DIRETTA', 'tr': 'CANLI YEREL HAVA DURUMU', 'id': 'CUACA LOKAL LANGSUNG', 'ru': 'ПОГОДА СЕЙЧАС', 'zh': '实时当地天气', 'ja': '現在の天気', 'ko': '실시간 현지 날씨'},
  'Wind': {'ar': 'الرياح', 'es': 'Viento', 'pt': 'Vento', 'de': 'Wind', 'it': 'Vento', 'tr': 'Rüzgar', 'id': 'Angin', 'ru': 'Ветер', 'zh': '风速', 'ja': '風速', 'ko': '바람'},
  'Humidity': {'ar': 'الرطوبة', 'es': 'Humedad', 'pt': 'Umidade', 'de': 'Feuchte', 'it': 'Umidità', 'tr': 'Nem', 'id': 'Kelembapan', 'ru': 'Влажность', 'zh': '湿度', 'ja': '湿度', 'ko': '습도'},
  'Rain': {'ar': 'المطر', 'es': 'Lluvia', 'pt': 'Chuva', 'de': 'Regen', 'it': 'Pioggia', 'tr': 'Yağış', 'id': 'Hujan', 'ru': 'Осадки', 'zh': '降雨', 'ja': '降水', 'ko': '강수'},
  'Offline Mode (Cached Data)': {'ar': 'وضع عدم الاتصال (بيانات محفوظة)', 'es': 'Modo sin conexión (caché)', 'pt': 'Modo offline (cache local)', 'de': 'Offline-Modus (Zwischenspeicher)', 'it': 'Modalità offline (cache)', 'tr': 'Çevrimdışı Mod (Önbellek)', 'id': 'Mode Offline (Cache)', 'ru': 'Офлайн-режим (кэш)', 'zh': '离线模式（缓存数据）', 'ja': 'オフラインモード（キャッシュ）', 'ko': '오프라인 모드 (캐시)'},
  'Delete My Account': {'ar': 'حذف حسابي نهائياً', 'es': 'Eliminar mi cuenta', 'pt': 'Excluir minha conta', 'de': 'Konto löschen', 'it': 'Elimina account', 'tr': 'Hesabımı Sil', 'id': 'Hapus Akun Saya', 'ru': 'Удалить аккаунт', 'zh': '删除我的账户', 'ja': 'アカウントを削除', 'ko': '계정 삭제'},
  'Privacy Policy': {'ar': 'سياسة الخصوصية', 'es': 'Privacidad', 'pt': 'Privacidade', 'de': 'Datenschutz', 'it': 'Privacy', 'tr': 'Gizlilik', 'id': 'Privasi', 'ru': 'Конфиденциальность', 'zh': '隐私政策', 'ja': 'プライバシー', 'ko': '개인정보'},
  'Terms of Service': {'ar': 'شروط الاستخدام', 'es': 'Términos', 'pt': 'Termos', 'de': 'Nutzungsbedingungen', 'it': 'Termini', 'tr': 'Şartlar', 'id': 'Ketentuan', 'ru': 'Условия', 'zh': '使用条款', 'ja': '利用規約', 'ko': '이용약관'},
  'Share Visual Card': {'ar': 'مشاركة بطاقة مرئية', 'es': 'Compartir tarjeta visual', 'pt': 'Compartilhar cartão visual', 'de': 'Visuelle Karte teilen', 'it': 'Condividi scheda visiva', 'tr': 'Görsel Kart Paylaş', 'id': 'Bagikan Kartu Visual', 'ru': 'Поделиться карточкой', 'zh': '分享视觉卡片', 'ja': 'ビジュアルカードを共有', 'ko': '비주얼 카드 공유'},
  'Report Crescent Sighting': {'ar': 'الإبلاغ عن رؤية الهلال', 'es': 'Reportar avistamiento', 'pt': 'Registrar avistamento', 'de': 'Sichtung melden', 'it': 'Segnala avvistamento', 'tr': 'Hilal Gözlemi Bildir', 'id': 'Laporkan Rukyat Hilal', 'ru': 'Сообщить о наблюдении', 'zh': '上报新月观测', 'ja': '三日月観測を報告', 'ko': '초승달 관측 제보'},
  'VERIFIED COMMUNITY SIGHTINGS (NASA DE421)': {'ar': 'بلاغات الرصد المجتمعي (موثقة بـ NASA DE421)', 'es': 'AVISTAMIENTOS COMUNITARIOS (VERIFICADOS NASA)', 'pt': 'AVISTAMENTOS COMUNITÁRIOS (VERIFICADOS NASA)', 'de': 'GEMEINSCHAFTS-SICHTUNGEN (NASA GEPRÜFT)', 'it': 'AVVISTAMENTI COMUNITARI (VERIFICATI NASA)', 'tr': 'DOĞRULANMIŞ TOPLULUK GÖZLEMLERİ (NASA)', 'id': 'LAPORAN RUKYAT KOMUNITAS (VERIFIKASI NASA)', 'ru': 'НАБЛЮДЕНИЯ СООБЩЕСТВА (ПРОВЕРЕНО NASA)', 'zh': '社区新月观测报告（NASA 验证）', 'ja': 'コミュニティ観測報告（NASA検証済）', 'ko': '커뮤니티 관측 제보 (NASA 검증)'},
  'Live Magnetic Compass': {'ar': 'بوصلة مغناطيسية مباشرة', 'es': 'Brújula magnética en directo', 'pt': 'Bússola magnética ao vivo', 'de': 'Live-Magnetkompass', 'it': 'Bussola magnetica live', 'tr': 'Canlı Manyetik Pusula', 'id': 'Kompas Magnetik Langsung', 'ru': 'Живой магнитный компас', 'zh': '实时磁力罗盘', 'ja': 'ライブ磁気コンパス', 'ko': '실시간 자기 나침반'},
  'WESTERN HORIZON SKY VIEW (WHERE TO LOOK)': {'ar': 'محاكي الأفق الغربي (أين تنظر الليلة)', 'es': 'VISTA DEL HORIZONTE OESTE (DÓNDE MIRAR)', 'pt': 'VISTA DO HORIZONTE OESTE (ONDE OLHAR)', 'de': 'WESTHORIZONT-ANSICHT (WOHIN SCHAUEN)', 'it': 'VISTA ORIZZONTE OVEST (DOVE GUARDARE)', 'tr': 'BATI UFKU GÖRÜNÜMÜ (NEREYE BAKMALI)', 'id': 'SIMULASI UFUK BARAT (ARAH RUKYAT)', 'ru': 'ВИД ЗАПАДНОГО ГОРИЗОНТА (КУДА СМОТРЕТЬ)', 'zh': '西方地平线模拟（观测位置指引）', 'ja': '西の地平線シミュレーター（観測ガイド）', 'ko': '서쪽 지평선 시뮬레이터 (관측 방향)'},
  'WORLD CRESCENT VISIBILITY MAP (ODEH CURVES)': {'ar': 'خريطة رؤية الهلال العالمية (منحنيات عودة)', 'es': 'MAPA MUNDIAL DE VISIBILIDAD (CURVAS DE ODEH)', 'pt': 'MAPA MUNDIAL DE VISIBILIDADE (CURVAS DE ODEH)', 'de': 'WELTKARTE DER SICHTBARKEIT (ODEH-KURVEN)', 'it': 'MAPPA MONDIALE DI VISIBILITÀ (CURVE DI ODEH)', 'tr': 'DÜNYA HİLAL GÖRÜNÜRLÜK HARİTASI (ODEH)', 'id': 'PETA VISIBILITAS HILAL DUNIA (KURVA ODEH)', 'ru': 'МИРОВАЯ КАРТА ВИДИМОСТИ (КРИВЫЕ ОДЕХА)', 'zh': '全球新月可见度地图（Odeh 曲线）', 'ja': '世界三日月可視マップ（オデ曲線）', 'ko': '전 세계 초승달 가시 지도 (Odeh 곡선)'},
  'SCIENTIFIC PRAYER TIMES & QIBLA': {'ar': 'مواقيت الصلاة العلمية واتجاه القبلة', 'es': 'HORARIOS DE ORACIÓN Y QIBLA', 'pt': 'HORÁRIOS DE ORAÇÃO E QIBLA', 'de': 'GEBETSZEITEN & QIBLA-RICHTUNG', 'it': 'ORARI DI PREGHIERA E QIBLA', 'tr': 'NAMAZ VAKİTLERİ VE KIBLE', 'id': 'JADWAL SHOLAT ILMIAH & ARAH KIBLAT', 'ru': 'ВРЕМЯ НАМАЗА И КИБЛА', 'zh': '科学礼拜时间与朝向（Qibla）', 'ja': '礼拝時刻・キブラ（メッカ方位）', 'ko': '기도 시간 및 키블라 방향'},
  'Red Night-Vision Mode': {'ar': 'وضع الرؤية الليلية (أحمر فلكي)', 'es': 'Modo Visión Nocturna (Rojo)', 'pt': 'Modo Visão Noturna (Vermelho)', 'de': 'Rotlicht-Nachtsichtmodus', 'it': 'Modalità Visione Notturna (Rosso)', 'tr': 'Kırmızı Gece Görüş Modu', 'id': 'Mode Penglihatan Malam (Merah)', 'ru': 'Красный ночной режим', 'zh': '天文红光夜视模式', 'ja': '天体観測ナイトビジョン（赤色）', 'ko': '천문 적색 야간 모드'},
  'Switch Country': {'ar': 'تغيير البلد', 'es': 'Cambiar país', 'pt': 'Mudar país', 'de': 'Land wechseln', 'it': 'Cambia paese', 'tr': 'Ülke Değiştir', 'id': 'Ganti Negara', 'ru': 'Сменить страну', 'zh': '切换国家', 'ja': '国を変更', 'ko': '국가 변경'},
  'Sunrise': {'ar': 'الشروق', 'es': 'Alba', 'pt': 'Nascer', 'de': 'Aufgang', 'it': 'Alba', 'tr': 'Güneş', 'id': 'Syuruq', 'ru': 'Восход', 'zh': '日出', 'ja': '日の出', 'ko': '일출'},
  'Your Country': {'ar': 'بلدك', 'es': 'Tu país', 'pt': 'Seu país', 'de': 'Ihr Land', 'it': 'Il tuo paese', 'tr': 'Ülkeniz', 'id': 'Negara Anda', 'ru': 'Ваша страна', 'zh': '您的国家', 'ja': '現在国', 'ko': '내 국가'},
  'Qibla Direction • Makkah': {'ar': 'اتجاه القبلة • مكة المكرمة', 'es': 'Dirección Qibla • La Meca', 'pt': 'Direção Qibla • Meca', 'de': 'Qibla-Richtung • Mekka', 'it': 'Direzione Qibla • La Mecca', 'tr': 'Kıble Yönü • Mekke', 'id': 'Arah Kiblat • Makkah', 'ru': 'Направление Киблы • Мекка', 'zh': '朝向指引（Qibla）• 麦加', 'ja': 'キブラ方位 • メッカ', 'ko': '키블라 방향 • 메카'},
  'You are facing the Qibla (Makkah)!': {'ar': 'أنت في الاتجاه الصحيح نحو القبلة (مكة المكرمة)!', 'es': '¡Estás orientado hacia la Qibla (La Meca)!', 'pt': 'Você está voltado para a Qibla (Meca)!', 'de': 'Sie blicken genau Richtung Qibla (Mekka)!', 'it': 'Sei rivolto esattamente verso la Qibla (La Mecca)!', 'tr': 'Tam Kıble yönündesiniz (Mekke)!', 'id': 'Anda sudah menghadap tepat ke Kiblat (Makkah)!', 'ru': 'Вы стоите точно лицом к Кибле (Мекка)!', 'zh': '您已正对麦加朝向（Qibla）！', 'ja': 'メッカ（キブラ）の正確な方向を向いています！', 'ko': '정확히 메카(키블라) 방향을 향하고 있습니다!'},
  'Turn right toward the Kaaba': {'ar': 'استدر يميناً نحو الكعبة المشرفة', 'es': 'Gira a la derecha hacia la Kaaba', 'pt': 'Vire à direita em direção à Caaba', 'de': 'Nach rechts Richtung Kaaba drehen', 'it': 'Gira a destra verso la Kaaba', 'tr': 'Kâbe yönüne doğru sağa dönün', 'id': 'Putar ke kanan menuju Ka’bah', 'ru': 'Повернитесь направо к Каабе', 'zh': '向右转动面向天房（克尔白）', 'ja': 'カアバの方角へ右に回ってください', 'ko': '카바 방향으로 오른쪽으로 돌세요'},
  'Turn left toward the Kaaba': {'ar': 'استدر يساراً نحو الكعبة المشرفة', 'es': 'Gira a la izquierda hacia la Kaaba', 'pt': 'Vire à esquerda em direção à Caaba', 'de': 'Nach links Richtung Kaaba drehen', 'it': 'Gira a sinistra verso la Kaaba', 'tr': 'Kâbe yönüne doğru sola dönün', 'id': 'Putar ke kiri menuju Ka’bah', 'ru': 'Повернитесь налево к Каабе', 'zh': '向左转动面向天房（克尔白）', 'ja': 'カアバの方角へ左に回ってください', 'ko': '카바 방향으로 왼쪽으로 돌세요'},
  'Turn your device toward the Kaaba': {'ar': 'وجّه جهازك نحو الكعبة المشرفة', 'es': 'Gira tu dispositivo hacia la Kaaba', 'pt': 'Vire seu dispositivo em direção à Caaba', 'de': 'Drehen Sie Ihr Gerät Richtung Kaaba', 'it': 'Ruota il dispositivo verso la Kaaba', 'tr': 'Cihazınızı Kâbe yönüne çevirin', 'id': 'Arahkan perangkat Anda ke Ka’bah', 'ru': 'Поверните устройство к Каабе', 'zh': '转动设备使指针指向天房（克尔白）', 'ja': 'デバイスをカアバの方角へ向けてください', 'ko': '기기를 카바 방향으로 돌리세요'},
  'Hold your device flat and rotate until the needle reaches the Kaaba. The entire card turns green when aligned.': {'ar': 'أمسك جهازك بشكل أفقي واستدر حتى تصل الإبرة إلى الكعبة. يتحول المربع بالكامل إلى الأخضر عند التطابق.', 'es': 'Mantén tu dispositivo plano y gira hasta que la aguja alcance la Kaaba. Todo el bloque se ilumina en verde al alinearse.', 'pt': 'Segure seu dispositivo plano e gire até a agulha alcançar a Caaba. Todo o bloco fica verde quando alinhado.', 'de': 'Halten Sie Ihr Gerät waagerecht und drehen Sie es, bis die Nadel die Kaaba erreicht. Der gesamte Block leuchtet grün.', 'it': 'Tieni il dispositivo in piano e ruota finché l’ago raggiunge la Kaaba. L’intero blocco diventa verde quando sei allineato.', 'tr': 'Cihazınızı düz tutun ve ibre Kâbe’ye ulaşana kadar dönün. Hizalandığında tüm blok yeşile döner.', 'id': 'Pegang perangkat mendatar dan putar hingga jarum mencapai Ka’bah. Seluruh blok menyala hijau saat sejajar.', 'ru': 'Держите устройство ровно и поворачивайтесь, пока стрелка не совпадёт с Каабой. Весь блок станет зелёным.', 'zh': '请平握设备并旋转，直至指针与天房重合。对准后整个面板将变为绿色。', 'ja': 'デバイスを水平に保ち、針がカアバに重なるまで回転してください。一致するとパネル全体が緑色に光ります。', 'ko': '기기를 수평으로 들고 바늘이 카바에 닿을 때까지 회전하세요. 정렬되면 전체 카드가 녹색으로 변합니다.'},
  'Live compass sensor active': {'ar': 'مستشعر البوصلة يعمل مباشرة', 'es': 'Sensor de brújula activo en directo', 'pt': 'Sensor de bússola ativo ao vivo', 'de': 'Live-Kompasssensor aktiv', 'it': 'Sensore bussola attivo in diretta', 'tr': 'Canlı pusula sensörü aktif', 'id': 'Sensor kompas langsung aktif', 'ru': 'Датчик компаса активен', 'zh': '实时罗盘传感器已激活', 'ja': 'リアルタイムコンパス稼働中', 'ko': '실시간 나침반 센서 활성'},
  'Enable Compass Sensor': {'ar': 'تفعيل مستشعر البوصلة', 'es': 'Activar sensor de brújula', 'pt': 'Ativar sensor de bússola', 'de': 'Kompasssensor aktivieren', 'it': 'Attiva sensore bussola', 'tr': 'Pusula sensörünü etkinleştir', 'id': 'Aktifkan sensor kompas', 'ru': 'Включить датчик компаса', 'zh': '启用罗盘传感器', 'ja': 'コンパスセンサーを有効化', 'ko': '나침반 센서 활성화'},
  'Compass': {'ar': 'البوصلة', 'es': 'Brújula', 'pt': 'Bússola', 'de': 'Kompass', 'it': 'Bussola', 'tr': 'Pusula', 'id': 'Kompas', 'ru': 'Компас', 'zh': '罗盘', 'ja': 'コンパス', 'ko': '나침반'},
  'Sun / Moon': {'ar': 'الشمس / القمر', 'es': 'Sol / Luna', 'pt': 'Sol / Lua', 'de': 'Sonne / Mond', 'it': 'Sole / Luna', 'tr': 'Güneş / Ay', 'id': 'Matahari / Bulan', 'ru': 'Солнце / Луна', 'zh': '太阳 / 月亮', 'ja': '太陽 / 月', 'ko': '태양 / 달'},
  'Street Map': {'ar': 'الخريطة', 'es': 'Mapa', 'pt': 'Mapa', 'de': 'Karte', 'it': 'Mappa', 'tr': 'Harita', 'id': 'Peta Jalan', 'ru': 'Карта', 'zh': '街道地图', 'ja': '地図', 'ko': '지도'},
  'No compass chip detected (or HTTP browser). No need to install another app — use Sun/Moon or Street Map right here!': {'ar': 'لا يوجد مستشعر بوصلة في هذا الجهاز (أو المتصفح غير آمن HTTPS). لا تحتاج لتنزيل أي تطبيق آخر — استخدم وضع الشمس/القمر أو الخريطة هنا مباشرة!', 'es': 'Sin chip de brújula detectado (o navegador HTTP). No necesitas otra app: usa el modo Sol/Luna o el Mapa aquí mismo.', 'pt': 'Nenhum sensor de bússola detectado (ou navegador HTTP). Não precisa baixar outro app — use Sol/Lua ou Mapa aqui mesmo!', 'de': 'Kein Kompass-Chip erkannt (oder HTTP-Browser). Keine andere App nötig — nutzen Sie Sonne/Mond oder die Karte direkt hier!', 'it': 'Nessun sensore bussola rilevato (o browser HTTP). Nessuna app extra necessaria — usa Sole/Luna o Mappa qui!', 'tr': 'Pusula çipi algılanmadı (veya HTTP tarayıcı). Başka uygulama indirmenize gerek yok — Güneş/Ay veya Harita modunu hemen kullanın!', 'id': 'Sensor kompas tidak terdeteksi (atau browser HTTP). Tidak perlu aplikasi lain — gunakan mode Matahari/Bulan atau Peta di sini!', 'ru': 'Датчик компаса не найден (или браузер HTTP). Другое приложение не нужно — используйте режим Солнце/Луна или Карту прямо здесь!', 'zh': '未检测到磁力罗盘芯片（或非 HTTPS 浏览器）。无需下载其他应用，直接使用这里的“太阳/月亮”或“地图”模式即可！', 'ja': '磁気コンパスが検出されません（またはHTTP）。別アプリ不要で、そのまま太陽/月または地図モードでキブラを確認できます！', 'ko': '자기 나침반 칩이 감지되지 않습니다(또는 HTTP). 다른 앱을 설치할 필요 없이 여기서 태양/달 또는 지도 모드를 바로 사용하세요!'},
  'Green arrow from your exact street toward Makkah (no compass needed)': {'ar': 'السهم الأخضر ينطلق من موقعك المباشر نحو مكة المكرمة (بدون الحاجة لبوصلة)', 'es': 'Flecha verde desde tu calle exacta hacia La Meca (sin brújula)', 'pt': 'Seta verde da sua rua exata em direção a Meca (sem bússola)', 'de': 'Grüner Pfeil von Ihrer genauen Straße Richtung Mekka (ohne Kompass)', 'it': 'Freccia verde dalla tua strada esatta verso La Mecca (senza bussola)', 'tr': 'Bulunduğunuz sokaktan doğrudan Mekke’ye yeşil ok (pusula gerekmez)', 'id': 'Panah hijau dari jalan Anda langsung menuju Makkah (tanpa kompas)', 'ru': 'Зелёная стрелка от вашей улицы прямо к Мекке (без компаса)', 'zh': '绿色箭头从您所在街道直指麦加（无需罗盘）', 'ja': '現在地の通りからメッカへ伸びる緑の矢印（コンパス不要）', 'ko': '현재 거리에서 메카로 향하는 녹색 화살표(나침반 불필요)'},
  'Tap map for full screen': {'ar': 'اضغط على الخريطة لملء الشاشة', 'es': 'Toca el mapa para pantalla completa', 'pt': 'Toque no mapa para tela cheia', 'de': 'Karte antippen für Vollbild', 'it': 'Tocca la mappa per schermo intero', 'tr': 'Tam ekran için haritaya dokunun', 'id': 'Ketuk peta untuk layar penuh', 'ru': 'Нажмите на карту для полного экрана', 'zh': '点击地图全屏查看', 'ja': '地図をタップして全画面表示', 'ko': '지도를 탭하여 전체 화면 보기'},
  'Locate Me': {'ar': 'حدد موقعي', 'es': 'Ubicarme', 'pt': 'Localizar-me', 'de': 'Mein Standort', 'it': 'Localizzami', 'tr': 'Konumumu bul', 'id': 'Lokasi saya', 'ru': 'Найти меня', 'zh': '定位我的位置', 'ja': '現在地へ移動', 'ko': '내 위치 찾기'},
  'Exact GPS': {'ar': 'GPS دقيق', 'es': 'GPS exacto', 'pt': 'GPS exato', 'de': 'Genaues GPS', 'it': 'GPS preciso', 'tr': 'Hassas GPS', 'id': 'GPS akurat', 'ru': 'Точный GPS', 'zh': '精准定位', 'ja': '高精度GPS', 'ko': '정밀 GPS'},
  '3D Globe': {'ar': 'المرصد 3D', 'es': 'Globo 3D', 'pt': 'Globo 3D', 'de': '3D-Globus', 'it': 'Globo 3D', 'tr': '3B Küre', 'id': 'Bumi 3D', 'ru': '3D Глобус', 'zh': '3D地球', 'ja': '3D地球', 'ko': '3D지구'},
  '3D Observatory': {'ar': 'المرصد الفلكي 3D', 'es': 'Observatorio 3D', 'pt': 'Observatório 3D', 'de': '3D-Observatorium', 'it': 'Osservatorio 3D', 'tr': '3B Gözlemevi', 'id': 'Observatorium 3D', 'ru': '3D-обсерватория', 'zh': '3D天文台', 'ja': '3D天文台', 'ko': '3D천문대'},
  '3D ASTRONOMICAL OBSERVATORY': {'ar': 'المرصد الفلكي ثلاثي الأبعاد', 'es': 'OBSERVATORIO ASTRONÓMICO 3D', 'pt': 'OBSERVATÓRIO ASTRONÓMICO 3D', 'de': 'ASTRONOMISCHES 3D-OBSERVATORIUM', 'it': 'OSSERVATORIO ASTRONOMICO 3D', 'tr': '3B ASTRONOMİ GÖZLEMEVİ', 'id': 'OBSERVATORIUM ASTRONOMI 3D', 'ru': 'АСТРОНОМИЧЕСКАЯ 3D-ОБСЕРВАТОРИЯ', 'zh': '3D 天文观测台', 'ja': '3D 天文観測所', 'ko': '3D 천문 관측소'},
  '3D View': {'ar': 'عرض 3D', 'es': 'Vista 3D', 'pt': 'Vista 3D', 'de': '3D-Ansicht', 'it': 'Vista 3D', 'tr': '3B Görünüm', 'id': 'Tampilan 3D', 'ru': '3D Вид', 'zh': '3D视图', 'ja': '3D表示', 'ko': '3D보기'},
  'Open 3D Observatory': {'ar': 'فتح المرصد ثلاثي الأبعاد', 'es': 'Abrir Observatorio 3D', 'pt': 'Abrir Observatório 3D', 'de': '3D-Observatorium öffnen', 'it': 'Apri Osservatorio 3D', 'tr': '3B Gözlemevini Aç', 'id': 'Buka Observatorium 3D', 'ru': 'Открыть 3D-обсерваторию', 'zh': '打开 3D 观测台', 'ja': '3D観測所を開く', 'ko': '3D 관측소 열기'},
  'Explore Sun–Earth–Moon in 3D & global crescent visibility (195 countries)': {'ar': 'استكشف الشمس والأرض والقمر ثلاثي الأبعاد وخريطة رؤية الهلال (195 دولة)', 'es': 'Explora Sol–Tierra–Luna en 3D y visibilidad mundial del creciente (195 países)', 'pt': 'Explore Sol–Terra–Lua em 3D e visibilidade mundial do crescente (195 países)', 'de': 'Sonne–Erde–Mond in 3D & weltweite Mondsichel-Sichtbarkeit (195 Länder)', 'it': 'Esplora Sole–Terra–Luna in 3D e visibilità mondiale della falce (195 paesi)', 'tr': 'Güneş–Dünya–Ay 3B sistemi ve dünya hilal görünürlüğü (195 ülke)', 'id': 'Jelajahi Matahari–Bumi–Bulan 3D & visibilitas hilal dunia (195 negara)', 'ru': 'Солнце–Земля–Луна в 3D и мировая видимость серпа (195 стран)', 'zh': '探索日–地–月 3D 轨道与全球新月可见度预测（195个国家）', 'ja': '太陽・地球・月の3D軌道と世界の新月可視マップ（195カ国）', 'ko': '태양–지구–달 3D 시스템 및 전 세계 초승달 가시성(195개국)'},
  '3D Globe & Visibility': {'ar': 'الكرة الأرضية والرؤية 3D', 'es': 'Globo y Visibilidad 3D', 'pt': 'Globo e Visibilidade 3D', 'de': '3D-Globus & Sichtbarkeit', 'it': 'Globo e Visibilità 3D', 'tr': '3B Küre ve Görünürlük', 'id': 'Globe & Visibilitas 3D', 'ru': '3D Глобус и видимость', 'zh': '3D地球与可见度', 'ja': '3D地球・可視マップ', 'ko': '3D 지구 및 가시성'},
  '3D Sun–Earth–Moon': {'ar': 'الشمس والأرض والقمر 3D', 'es': 'Sol–Tierra–Luna 3D', 'pt': 'Sol–Terra–Lua 3D', 'de': 'Sonne–Erde–Mond 3D', 'it': 'Sole–Terra–Luna 3D', 'tr': 'Güneş–Dünya–Ay 3B', 'id': 'Matahari–Bumi–Bulan 3D', 'ru': 'Солнце–Земля–Луна 3D', 'zh': '日–地–月 3D 系统', 'ja': '太陽・地球・月 3D', 'ko': '태양–지구–달 3D'},
  '195 Countries': {'ar': '195 دولة', 'es': '195 Países', 'pt': '195 Países', 'de': '195 Länder', 'it': '195 Paesi', 'tr': '195 Ülke', 'id': '195 Negara', 'ru': '195 стран', 'zh': '195个国家', 'ja': '195カ国', 'ko': '195개국'},
  'Satellite': {'ar': 'القمر الصناعي', 'es': 'Satélite', 'pt': 'Satélite', 'de': 'Satellit', 'it': 'Satellite', 'tr': 'Uydu', 'id': 'Satelit', 'ru': 'Спутник', 'zh': '卫星图', 'ja': '航空写真', 'ko': '위성'},
  'Map': {'ar': 'خريطة', 'es': 'Mapa', 'pt': 'Mapa', 'de': 'Karte', 'it': 'Mappa', 'tr': 'Harita', 'id': 'Peta', 'ru': 'Карта', 'zh': '地图', 'ja': '地図', 'ko': '지도'},
  'Finding nearby mosques, pharmacies, bakeries & restaurants…': {'ar': 'جاري البحث عن المساجد والصيدليات والمخابز والمطاعم القريبة…', 'es': 'Buscando mezquitas, farmacias, panaderías y restaurantes cercanos…', 'pt': 'Buscando mesquitas, farmácias, padarias e restaurantes próximos…', 'de': 'Suche Moscheen, Apotheken, Bäckereien & Restaurants in der Nähe…', 'it': 'Ricerca di moschee, farmacie, panetterie e ristoranti vicini…', 'tr': 'Yakındaki cami, eczane, fırın ve restoranlar aranıyor…', 'id': 'Mencari masjid, apotek, toko roti & restoran terdekat…', 'ru': 'Поиск ближайших мечетей, аптек, пекарен и ресторанов…', 'zh': '正在查找附近的清真寺、药店、面包房和餐厅…', 'ja': '周辺のモスク・薬局・パン屋・レストランを検索中…', 'ko': '주변 모스크, 약국, 빵집, 식당 검색 중…'},
  'Prayer Alarms & Method': {'ar': 'تنبيهات الصلاة وطريقة الحساب', 'es': 'Alarmas y método de oración', 'pt': 'Alertas e método de oração', 'de': 'Gebetswecker & Berechnung', 'it': 'Avvisi e metodo di preghiera', 'tr': 'Namaz Hatırlatıcı & Yöntem', 'id': 'Pengingat & Metode Salat', 'ru': 'Напоминания и метод намаза', 'zh': '礼拜提醒与计算方式', 'ja': '礼拝アラーム・計算方式', 'ko': '예배 알림 및 계산 방식'},
  'Adhan, Muezzins & Prayer Alarms': {'ar': 'الأذان والمؤذنون وتنبيهات الصلاة', 'es': 'Adhan, Muecines y Alarmas de Oración', 'pt': 'Adhan, Muezins e Alertas de Oração', 'de': 'Adhan, Muezzine & Gebetswecker', 'it': 'Adhan, Muezzin e Avvisi di Preghiera', 'tr': 'Ezan, Müezzinler ve Namaz Uyarıları', 'id': 'Azan, Muazin & Pengingat Salat', 'ru': 'Азан, муэдзины и оповещения', 'zh': '宣礼员声音与礼拜提醒', 'ja': 'アザーン・ムアッジンと礼拝通知', 'ko': '아잔, 무아진 및 예배 알림'},
  'Choose Your Muezzin (Adhan Voice)': {'ar': 'اختر صوت المؤذن (نغمة الأذان)', 'es': 'Elige tu Muecín (Voz del Adhan)', 'pt': 'Escolha o seu Muezim (Voz do Adhan)', 'de': 'Wählen Sie Ihren Muezzin (Adhan-Stimme)', 'it': 'Scegli il tuo Muezzin (Voce Adhan)', 'tr': 'Müezzin Seçin (Ezan Sesi)', 'id': 'Pilih Suara Muazin (Azan)', 'ru': 'Выберите голос муэдзина (Азан)', 'zh': '选择宣礼员（宣礼声）', 'ja': 'ムアッジン（アザーン音声）を選択', 'ko': '무아진(아잔 음성) 선택'},
  'Special Fajr Adhan (Makkah)': {'ar': 'أذان الفجر الخاص (مكة المكرمة)', 'es': 'Adhan especial de Fajr (La Meca)', 'pt': 'Adhan especial de Fajr (Meca)', 'de': 'Spezieller Fajr-Adhan (Mekka)', 'it': 'Adhan speciale del Fajr (La Mecca)', 'tr': 'Özel Sabah Ezanı (Mekke)', 'id': 'Azan Subuh Khusus (Makkah)', 'ru': 'Особый Фаджр-азан (Мекка)', 'zh': '晨礼专属宣礼（麦加）', 'ja': 'ファジュル専用アザーン（メッカ）', 'ko': '파즈르 특별 아잔(메카)'},
  'Listen': {'ar': 'استماع', 'es': 'Escuchar', 'pt': 'Ouvir', 'de': 'Anhören', 'it': 'Ascolta', 'tr': 'Dinle', 'id': 'Dengar', 'ru': 'Слушать', 'zh': '试听', 'ja': '試聴', 'ko': '듣기'},
  'Stop': {'ar': 'إيقاف', 'es': 'Parar', 'pt': 'Parar', 'de': 'Stopp', 'it': 'Stop', 'tr': 'Durdur', 'id': 'Berhenti', 'ru': 'Стоп', 'zh': '停止', 'ja': '停止', 'ko': '정지'},
  '🕌 Adhan Playing': {'ar': '🕌 الأذان يُرفع الآن', 'es': '🕌 Adhan sonando', 'pt': '🕌 Adhan tocando', 'de': '🕌 Adhan läuft', 'it': '🕌 Adhan in corso', 'tr': '🕌 Ezan Okunuyor', 'id': '🕌 Azan Sedang Berkumandang', 'ru': '🕌 Звучит Азан', 'zh': '🕌 正在播放宣礼', 'ja': '🕌 アザーン再生中', 'ko': '🕌 아잔 재생 중'},
  'Calculation Method': {'ar': 'طريقة الحساب الرسمية', 'es': 'Método de cálculo', 'pt': 'Método de cálculo', 'de': 'Berechnungsmethode', 'it': 'Metodo di calcolo', 'tr': 'Hesaplama Yöntemi', 'id': 'Metode Perhitungan', 'ru': 'Метод расчёта', 'zh': '官方计算标准', 'ja': '計算方式', 'ko': '계산 방식'},
  'Auto (Country)': {'ar': 'تلقائي (حسب البلد)', 'es': 'Auto (País)', 'pt': 'Auto (País)', 'de': 'Auto (Land)', 'it': 'Auto (Paese)', 'tr': 'Otomatik (Ülke)', 'id': 'Otomatis (Negara)', 'ru': 'Авто (Страна)', 'zh': '自动（按国家）', 'ja': '自動（国別）', 'ko': '자동(국가별)'},
  'Daily Prayer Reminders': {'ar': 'تذكيرات الصلوات اليومية', 'es': 'Recordatorios de oración diarios', 'pt': 'Lembretes diários de oração', 'de': 'Tägliche Gebetserinnerungen', 'it': 'Promemoria quotidiani', 'tr': 'Günlük Namaz Bildirimleri', 'id': 'Pengingat Salat Harian', 'ru': 'Ежедневные напоминания', 'zh': '每日礼拜提醒', 'ja': '毎日の礼拝リマインダー', 'ko': '매일 예배 알림'},
  'At exact time': {'ar': 'في الوقت تماماً', 'es': 'A la hora exacta', 'pt': 'Na hora exata', 'de': 'Zur genauen Zeit', 'it': 'All’ora esatta', 'tr': 'Tam vaktinde', 'id': 'Tepat waktu', 'ru': 'Точно вовремя', 'zh': '准时提醒', 'ja': '定刻に通知', 'ko': '정시에 알림'},
  '10 min before': {'ar': 'قبل 10 دقائق', 'es': '10 min antes', 'pt': '10 min antes', 'de': '10 Min. vorher', 'it': '10 min prima', 'tr': '10 dk önce', 'id': '10 menit sebelumnya', 'ru': 'За 10 мин', 'zh': '提前10分钟', 'ja': '10分前に通知', 'ko': '10분 전 알림'},
  'Alarms': {'ar': 'تنبيهات', 'es': 'Alertas', 'pt': 'Alertas', 'de': 'Wecker', 'it': 'Avvisi', 'tr': 'Hatırlat', 'id': 'Alarm', 'ru': 'Оповещ.', 'zh': '提醒', 'ja': '通知', 'ko': '알림'},
  'Download Prayer Times PDF': {'ar': 'تحميل جدول مواقيت الصلاة PDF', 'es': 'Descargar PDF de horarios de oración', 'pt': 'Baixar PDF dos horários de oração', 'de': 'Gebetszeiten-PDF herunterladen', 'it': 'Scarica PDF orari di preghiera', 'tr': 'Namaz Vakitleri PDF İndir', 'id': 'Unduh PDF Jadwal Salat', 'ru': 'Скачать PDF расписания намаза', 'zh': '下载礼拜时间彩色 PDF', 'ja': '礼拝時刻表PDFをダウンロード', 'ko': '예배 시간표 PDF 다운로드'},
  'Updated times': {'ar': 'مواقيت محدثة', 'es': 'Horarios actualizados', 'pt': 'Horários atualizados', 'de': 'Aktualisierte Zeiten', 'it': 'Orari aggiornati', 'tr': 'Güncel vakitler', 'id': 'Jadwal terbaru', 'ru': 'Обновлённое время', 'zh': '最新时间变化', 'ja': '時刻更新', 'ko': '시간 변경'},
  'Mosque': {'ar': 'المسجد', 'es': 'Mezquita', 'pt': 'Mesquita', 'de': 'Moschee', 'it': 'Moschea', 'tr': 'Cami', 'id': 'Masjid', 'ru': 'Мечеть', 'zh': '清真寺', 'ja': 'モスク', 'ko': '모스크'},
  'Adhan = exact astronomical entry • Mosque = congregation (Iqamah)': {'ar': 'الأذان = دخول الوقت الفلكي بدقة • المسجد = الإقامة', 'es': 'Adhan = inicio astronómico exacto • Mezquita = Iqamah', 'pt': 'Adhan = início astronômico exato • Mesquita = Iqamah', 'de': 'Adhan = genauer astronomischer Beginn • Moschee = Iqamah', 'it': 'Adhan = inizio astronomico esatto • Moschea = Iqamah', 'tr': 'Ezan = kesin astronomik vakit • Cami = cemaat (İkamet)', 'id': 'Azan = awal waktu astronomis tepat • Masjid = Iqamah', 'ru': 'Азан = точное астрономическое время • Мечеть = Икамат', 'zh': '宣礼 = 精确天文入时 • 清真寺 = 集体礼拜', 'ja': 'アザーン = 天文開始時刻 • モスク = 集団礼拝', 'ko': '아잔 = 정확한 천문 시작 시각 • 모스크 = 합동 예배'},
  'Method': {'ar': 'الطريقة', 'es': 'Método', 'pt': 'Método', 'de': 'Methode', 'it': 'Metodo', 'tr': 'Yöntem', 'id': 'Metode', 'ru': 'Метод', 'zh': '计算方式', 'ja': '計算方式', 'ko': '계산 방식'},
  'Muslim World League (MWL)': {'ar': 'رابطة العالم الإسلامي (MWL)', 'es': 'Liga Mundial Islámica (MWL)', 'pt': 'Liga Islâmica Mundial (MWL)', 'de': 'Islamische Weltliga (MWL)', 'it': 'Lega Musulmana Mondiale (MWL)', 'tr': 'Dünya İslam Birliği (MWL)', 'id': 'Liga Muslim Dunia (MWL)', 'ru': 'Всемирная исламская лига (MWL)', 'zh': '世界伊斯兰联盟 (MWL)', 'ja': '世界イスラム連盟 (MWL)', 'ko': '세계이슬람연맹 (MWL)'},
  'Umm al-Qura (Makkah)': {'ar': 'أم القرى (مكة المكرمة)', 'es': 'Umm al-Qura (La Meca)', 'pt': 'Umm al-Qura (Meca)', 'de': 'Umm al-Qura (Mekka)', 'it': 'Umm al-Qura (La Mecca)', 'tr': 'Ümmül Kura (Mekke)', 'id': 'Ummul Qura (Makkah)', 'ru': 'Умм аль-Кура (Мекка)', 'zh': '乌姆古拉（麦加）', 'ja': 'ウンム・アル・クラー（メッカ）', 'ko': '움 알 쿠라(메카)'},
  'ISNA (North America)': {'ar': 'إسنا (أمريكا الشمالية)', 'es': 'ISNA (Norteamérica)', 'pt': 'ISNA (América do Norte)', 'de': 'ISNA (Nordamerika)', 'it': 'ISNA (Nord America)', 'tr': 'ISNA (Kuzey Amerika)', 'id': 'ISNA (Amerika Utara)', 'ru': 'ISNA (Северная Америка)', 'zh': 'ISNA（北美）', 'ja': 'ISNA（北米）', 'ko': 'ISNA(북미)'},
  'Egyptian Authority': {'ar': 'الهيئة المصرية العامة للمساحة', 'es': 'Autoridad Egipcia', 'pt': 'Autoridade Egípcia', 'de': 'Ägyptische Behörde', 'it': 'Autorità Egiziana', 'tr': 'Mısır Genel Kurumu', 'id': 'Otoritas Mesir', 'ru': 'Египетское управление', 'zh': '埃及测量总局', 'ja': 'エジプト測量庁', 'ko': '이집트 측량청'},
  'Univ. of Karachi': {'ar': 'جامعة كراتشي', 'es': 'Univ. de Karachi', 'pt': 'Univ. de Karachi', 'de': 'Univ. Karatschi', 'it': 'Univ. di Karachi', 'tr': 'Karaçi Üniversitesi', 'id': 'Univ. Karachi', 'ru': 'Университет Карачи', 'zh': '卡拉奇大学', 'ja': 'カラチ大学', 'ko': '카라치 대학교'},
  '100% self-contained (NASA JPL DE421) — works on every phone even without a compass chip.': {'ar': 'يعمل ذاتياً 100% (NASA JPL DE421) على جميع الهواتف حتى بدون مستشعر بوصلة.', 'es': '100% autónomo (NASA JPL DE421) — funciona en cualquier teléfono sin brújula.', 'pt': '100% autônomo (NASA JPL DE421) — funciona em qualquer celular mesmo sem bússola.', 'de': '100 % eigenständig (NASA JPL DE421) — funktioniert auf jedem Handy ohne Kompass.', 'it': '100% autonomo (NASA JPL DE421) — funziona su ogni telefono anche senza bussola.', 'tr': '%100 bağımsız (NASA JPL DE421) — pusula çipi olmayan her telefonda çalışır.', 'id': '100% mandiri (NASA JPL DE421) — bekerja di semua ponsel tanpa sensor kompas.', 'ru': '100% автономно (NASA JPL DE421) — работает на любом телефоне без компаса.', 'zh': '100% 自主运行（NASA JPL DE421）— 无罗盘芯片的手机同样适用。', 'ja': '100%自律動作（NASA JPL DE421）— コンパス非搭載スマホでも利用可能。', 'ko': '100% 자체 작동(NASA JPL DE421) — 나침반 칩이 없는 휴대폰에서도 작동합니다.'},
  'Your exact street at center — follow the green line straight to the Kaaba (Makkah).': {'ar': 'موقعك الدقيق في المركز — اتبع الخط الأخضر مباشرة نحو الكعبة المشرفة (مكة).', 'es': 'Tu calle en el centro — sigue la línea verde directamente hacia la Kaaba (La Meca).', 'pt': 'Sua rua no centro — siga a linha verde direto para a Caaba (Meca).', 'de': 'Ihre Straße in der Mitte — folgen Sie der grünen Linie direkt zur Kaaba (Mekka).', 'it': 'La tua strada al centro — segui la linea verde direttamente verso la Kaaba (La Mecca).', 'tr': 'Sokağınız merkezde — yeşil çizgiyi doğrudan Kâbe’ye (Mekke) takip edin.', 'id': 'Jalan Anda di tengah — ikuti garis hijau langsung menuju Ka’bah (Makkah).', 'ru': 'Ваша улица в центре — следуйте по зелёной линии прямо к Каабе (Мекка).', 'zh': '您的位置在中心 — 沿绿线直指麦加天房（克尔白）。', 'ja': '現在地が中心です — 緑のラインの方向がメッカ（カアバ）です。', 'ko': '현재 위치가 중앙입니다 — 녹색 선을 따라 메카(카바) 방향을 확인하세요.'},
  'Face the Sun (☀️): the Kaaba is straight ahead!': {'ar': 'استقبل الشمس (☀️): الكعبة أمامك مباشرة!', 'es': 'Mira hacia el Sol (☀️): ¡la Kaaba está justo enfrente!', 'pt': 'Fique de frente para o Sol (☀️): a Caaba está bem à frente!', 'de': 'Schauen Sie zur Sonne (☀️): Die Kaaba ist genau vor Ihnen!', 'it': 'Guarda il Sole (☀️): la Kaaba è esattamente davanti a te!', 'tr': 'Güneşe dönün (☀️): Kâbe tam karşınızda!', 'id': 'Hadap ke Matahari (☀️): Ka’bah tepat di depan Anda!', 'ru': 'Встаньте лицом к Солнцу (☀️): Кааба прямо перед вами!', 'zh': '面向太阳（☀️）：天房就在正前方！', 'ja': '太陽（☀️）を向いてください：カアバは正面です！', 'ko': '태양(☀️)을 바라보세요: 카바가 바로 정면에 있습니다!'},
  'Face the Sun (☀️): the Kaaba is slightly to your right': {'ar': 'استقبل الشمس (☀️): الكعبة على يمينك قليلاً', 'es': 'Mira hacia el Sol (☀️): la Kaaba está ligeramente a tu derecha', 'pt': 'Fique de frente para o Sol (☀️): a Caaba está um pouco à direita', 'de': 'Schauen Sie zur Sonne (☀️): Die Kaaba ist leicht rechts', 'it': 'Guarda il Sole (☀️): la Kaaba è leggermente alla tua destra', 'tr': 'Güneşe dönün (☀️): Kâbe hafif sağınızda', 'id': 'Hadap ke Matahari (☀️): Ka’bah sedikit di kanan Anda', 'ru': 'Встаньте лицом к Солнцу (☀️): Кааба чуть правее', 'zh': '面向太阳（☀️）：天房在您的右前方', 'ja': '太陽（☀️）を向いてください：カアバは少し右斜め前です', 'ko': '태양(☀️)을 바라보세요: 카바는 약간 오른쪽에 있습니다'},
  'Face the Sun (☀️): the Kaaba is to your right': {'ar': 'استقبل الشمس (☀️): الكعبة على يمينك', 'es': 'Mira hacia el Sol (☀️): la Kaaba está a tu derecha', 'pt': 'Fique de frente para o Sol (☀️): a Caaba está à sua direita', 'de': 'Schauen Sie zur Sonne (☀️): Die Kaaba ist rechts von Ihnen', 'it': 'Guarda il Sole (☀️): la Kaaba è alla tua destra', 'tr': 'Güneşe dönün (☀️): Kâbe sağınızda', 'id': 'Hadap ke Matahari (☀️): Ka’bah di sebelah kanan Anda', 'ru': 'Встаньте лицом к Солнцу (☀️): Кааба справа от вас', 'zh': '面向太阳（☀️）：天房在您的右侧', 'ja': '太陽（☀️）を向いてください：カアバは右方向です', 'ko': '태양(☀️)을 바라보세요: 카바는 오른쪽에 있습니다'},
  'Face the Sun (☀️): the Kaaba is behind you to the right': {'ar': 'استقبل الشمس (☀️): الكعبة خلفك إلى اليمين', 'es': 'Mira hacia el Sol (☀️): la Kaaba está detrás de ti a la derecha', 'pt': 'Fique de frente para o Sol (☀️): a Caaba está atrás à direita', 'de': 'Schauen Sie zur Sonne (☀️): Die Kaaba ist rechts hinter Ihnen', 'it': 'Guarda il Sole (☀️): la Kaaba è dietro di te a destra', 'tr': 'Güneşe dönün (☀️): Kâbe sağ arkanızda', 'id': 'Hadap ke Matahari (☀️): Ka’bah di belakang kanan Anda', 'ru': 'Встаньте лицом к Солнцу (☀️): Кааба сзади справа', 'zh': '面向太阳（☀️）：天房在您的右后方', 'ja': '太陽（☀️）を向いてください：カアバは右後ろです', 'ko': '태양(☀️)을 바라보세요: 카바는 오른쪽 뒤에 있습니다'},
  'Turn your back to the Sun (☀️): the Kaaba is straight ahead!': {'ar': 'اجعل الشمس خلف ظهرك (☀️): الكعبة أمامك مباشرة!', 'es': 'Da la espalda al Sol (☀️): ¡la Kaaba está justo enfrente!', 'pt': 'Fique de costas para o Sol (☀️): a Caaba está bem à frente!', 'de': 'Drehen Sie der Sonne (☀️) den Rücken zu: Die Kaaba ist vor Ihnen!', 'it': 'Dai le spalle al Sole (☀️): la Kaaba è davanti a te!', 'tr': 'Sırtınızı Güneşe dönün (☀️): Kâbe tam karşınızda!', 'id': 'Membelakangi Matahari (☀️): Ka’bah tepat di depan Anda!', 'ru': 'Встаньте спиной к Солнцу (☀️): Кааба прямо перед вами!', 'zh': '背对太阳（☀️）：天房就在正前方！', 'ja': '太陽（☀️）を背にしてください：カアバは正面です！', 'ko': '태양(☀️)을 등지세요: 카바가 바로 정면에 있습니다!'},
  'Face the Sun (☀️): the Kaaba is behind you to the left': {'ar': 'استقبل الشمس (☀️): الكعبة خلفك إلى اليسار', 'es': 'Mira hacia el Sol (☀️): la Kaaba está detrás de ti a la izquierda', 'pt': 'Fique de frente para o Sol (☀️): a Caaba está atrás à esquerda', 'de': 'Schauen Sie zur Sonne (☀️): Die Kaaba ist links hinter Ihnen', 'it': 'Guarda il Sole (☀️): la Kaaba è dietro di te a sinistra', 'tr': 'Güneşe dönün (☀️): Kâbe sol arkanızda', 'id': 'Hadap ke Matahari (☀️): Ka’bah di belakang kiri Anda', 'ru': 'Встаньте лицом к Солнцу (☀️): Кааба сзади слева', 'zh': '面向太阳（☀️）：天房在您的左后方', 'ja': '太陽（☀️）を向いてください：カアバは左後ろです', 'ko': '태양(☀️)을 바라보세요: 카바는 왼쪽 뒤에 있습니다'},
  'Face the Sun (☀️): the Kaaba is to your left': {'ar': 'استقبل الشمس (☀️): الكعبة على يسارك', 'es': 'Mira hacia el Sol (☀️): la Kaaba está a tu izquierda', 'pt': 'Fique de frente para o Sol (☀️): a Caaba está à sua esquerda', 'de': 'Schauen Sie zur Sonne (☀️): Die Kaaba ist links von Ihnen', 'it': 'Guarda il Sole (☀️): la Kaaba è alla tua sinistra', 'tr': 'Güneşe dönün (☀️): Kâbe solunuzda', 'id': 'Hadap ke Matahari (☀️): Ka’bah di sebelah kiri Anda', 'ru': 'Встаньте лицом к Солнцу (☀️): Кааба слева от вас', 'zh': '面向太阳（☀️）：天房在您的左侧', 'ja': '太陽（☀️）を向いてください：カアバは左方向です', 'ko': '태양(☀️)을 바라보세요: 카바는 왼쪽에 있습니다'},
  'Face the Sun (☀️): the Kaaba is slightly to your left': {'ar': 'استقبل الشمس (☀️): الكعبة على يسارك قليلاً', 'es': 'Mira hacia el Sol (☀️): la Kaaba está ligeramente a tu izquierda', 'pt': 'Fique de frente para o Sol (☀️): a Caaba está um pouco à esquerda', 'de': 'Schauen Sie zur Sonne (☀️): Die Kaaba ist leicht links', 'it': 'Guarda il Sole (☀️): la Kaaba è leggermente alla tua sinistra', 'tr': 'Güneşe dönün (☀️): Kâbe hafif solunuzda', 'id': 'Hadap ke Matahari (☀️): Ka’bah sedikit di kiri Anda', 'ru': 'Встаньте лицом к Солнцу (☀️): Кааба чуть левее', 'zh': '面向太阳（☀️）：天房在您的左前方', 'ja': '太陽（☀️）を向いてください：カアバは少し左斜め前です', 'ko': '태양(☀️)을 바라보세요: 카바는 약간 왼쪽에 있습니다'},
  'Face the Moon (🌙): the Kaaba is straight ahead!': {'ar': 'استقبل القمر (🌙): الكعبة أمامك مباشرة!', 'es': 'Mira hacia la Luna (🌙): ¡la Kaaba está justo enfrente!', 'pt': 'Fique de frente para a Lua (🌙): a Caaba está bem à frente!', 'de': 'Schauen Sie zum Mond (🌙): Die Kaaba ist genau vor Ihnen!', 'it': 'Guarda la Luna (🌙): la Kaaba è esattamente davanti a te!', 'tr': 'Ay’a dönün (🌙): Kâbe tam karşınızda!', 'id': 'Hadap ke Bulan (🌙): Ka’bah tepat di depan Anda!', 'ru': 'Встаньте лицом к Луне (🌙): Кааба прямо перед вами!', 'zh': '面向月亮（🌙）：天房就在正前方！', 'ja': '月（🌙）を向いてください：カアバは正面です！', 'ko': '달(🌙)을 바라보세요: 카바가 바로 정면에 있습니다!'},
  'Face the Moon (🌙): the Kaaba is to your right': {'ar': 'استقبل القمر (🌙): الكعبة على يمينك', 'es': 'Mira hacia la Luna (🌙): la Kaaba está a tu derecha', 'pt': 'Fique de frente para a Lua (🌙): a Caaba está à sua direita', 'de': 'Schauen Sie zum Mond (🌙): Die Kaaba ist rechts von Ihnen', 'it': 'Guarda la Luna (🌙): la Kaaba è alla tua destra', 'tr': 'Ay’a dönün (🌙): Kâbe sağınızda', 'id': 'Hadap ke Bulan (🌙): Ka’bah di sebelah kanan Anda', 'ru': 'Встаньте лицом к Луне (🌙): Кааба справа от вас', 'zh': '面向月亮（🌙）：天房在您的右侧', 'ja': '月（🌙）を向いてください：カアバは右方向です', 'ko': '달(🌙)을 바라보세요: 카바는 오른쪽에 있습니다'},
  'Face the Moon (🌙): the Kaaba is to your left': {'ar': 'استقبل القمر (🌙): الكعبة على يسارك', 'es': 'Mira hacia la Luna (🌙): la Kaaba está a tu izquierda', 'pt': 'Fique de frente para a Lua (🌙): a Caaba está à sua esquerda', 'de': 'Schauen Sie zum Mond (🌙): Die Kaaba ist links von Ihnen', 'it': 'Guarda la Luna (🌙): la Kaaba è alla tua sinistra', 'tr': 'Ay’a dönün (🌙): Kâbe solunuzda', 'id': 'Hadap ke Bulan (🌙): Ka’bah di sebelah kiri Anda', 'ru': 'Встаньте лицом к Луне (🌙): Кааба слева от вас', 'zh': '面向月亮（🌙）：天房在您的左侧', 'ja': '月（🌙）を向いてください：カアバは左方向です', 'ko': '달(🌙)을 바라보세요: 카바는 왼쪽에 있습니다'},
  'Turn your back to the Moon (🌙): the Kaaba is straight ahead!': {'ar': 'اجعل القمر خلف ظهرك (🌙): الكعبة أمامك مباشرة!', 'es': 'Da la espalda a la Luna (🌙): ¡la Kaaba está justo enfrente!', 'pt': 'Fique de costas para a Lua (🌙): a Caaba está bem à frente!', 'de': 'Drehen Sie dem Mond (🌙) den Rücken zu: Die Kaaba ist vor Ihnen!', 'it': 'Dai le spalle alla Luna (🌙): la Kaaba è davanti a te!', 'tr': 'Sırtınızı Ay’a dönün (🌙): Kâbe tam karşınızda!', 'id': 'Membelakangi Bulan (🌙): Ka’bah tepat di depan Anda!', 'ru': 'Встаньте спиной к Луне (🌙): Кааба прямо перед вами!', 'zh': '背对月亮（🌙）：天房就在正前方！', 'ja': '月（🌙）を背にしてください：カアバは正面です！', 'ko': '달(🌙)을 등지세요: 카바가 바로 정면에 있습니다!'},
  'No magnetic compass sensor detected on this device. Open WeerWi on a smartphone or sensor-equipped device for live rotation.': {'ar': 'لم يتم اكتشاف مستشعر بوصلة مغناطيسية في هذا الجهاز. افتح WeerWi على هاتفك لتحريك الإبرة تلقائياً أثناء الدوران.', 'es': 'No se detectó brújula magnética en este dispositivo. Abre WeerWi en tu teléfono para ver la aguja girar en tiempo real.', 'pt': 'Nenhum sensor de bússola detectado neste dispositivo. Abra o WeerWi no celular para a agulha girar ao vivo.', 'de': 'Kein magnetischer Kompasssensor auf diesem Gerät erkannt. Öffnen Sie WeerWi auf dem Smartphone für Live-Drehung.', 'it': 'Nessun sensore bussola rilevato su questo dispositivo. Apri WeerWi sullo smartphone per la rotazione in diretta.', 'tr': 'Bu cihazda manyetik pusula sensörü algılanmadı. Canlı dönüş için WeerWi’yi telefonunuzda açın.', 'id': 'Sensor kompas magnetik tidak terdeteksi di perangkat ini. Buka WeerWi di ponsel untuk rotasi langsung.', 'ru': 'На этом устройстве нет магнитного компаса. Откройте WeerWi на смартфоне для вращения стрелки в реальном времени.', 'zh': '此设备未检测到磁力罗盘传感器。请在智能手机上打开 WeerWi 以实时旋转指针。', 'ja': 'この端末には磁気コンパスセンサーが検出されませんでした。スマートフォンで開くとリアルタイムで針が動きます。', 'ko': '이 기기에서 자기 나침반 센서가 감지되지 않았습니다. 스마트폰에서 WeerWi를 열면 실시간으로 회전합니다.'},
};

/// Traduit n'importe quelle chaîne `_tr(fr, en)` dans les 13 langues mondiales.
String translateUi(String lang, String fr, String en) {
  if (lang == 'fr') return fr;
  if (lang == 'en') return en;
  final exact = _kDict[en]?[lang];
  if (exact != null) return exact;

  // Patterns dynamiques (avec variables interpolées)
  if (en.startsWith('All (') && en.endsWith(')')) {
    final allW = _kDict['All']?[lang] ?? 'All';
    return '$allW ${en.substring(4)}';
  }
  if (en.startsWith('THE 3 SIGHTING EVENINGS IN ')) {
    final city = en.substring('THE 3 SIGHTING EVENINGS IN '.length);
    const prefix = {
      'ar': 'أمسيات الرصد الثلاث في ',
      'es': 'LAS 3 NOCHES DE OBSERVACIÓN EN ',
      'pt': 'AS 3 NOITES DE OBSERVAÇÃO EM ',
      'de': 'DIE 3 SICHTUNGSABENDE IN ',
      'it': 'LE 3 SERE DI OSSERVAZIONE A ',
      'tr': '3 GÖZLEM AKŞAMI — ',
      'id': '3 MALAM PENGAMATAN DI ',
      'ru': '3 ВЕЧЕРА НАБЛЮДЕНИЯ В ',
      'zh': '三晚观测详情 — ',
      'ja': '3夜の観測予測 — ',
      'ko': '3일간의 관측 예보 — ',
    };
    return '${prefix[lang] ?? 'THE 3 SIGHTING EVENINGS IN '}$city';
  }
  if (en.startsWith('Phone (') && en.endsWith(')')) {
    final inside = en.substring(7, en.length - 1);
    const lbl = {
      'ar': 'الهاتف', 'es': 'Teléfono', 'pt': 'Telefone', 'de': 'Telefon',
      'it': 'Telefono', 'tr': 'Telefon', 'id': 'Telepon', 'ru': 'Телефон',
      'zh': '电话', 'ja': '電話番号', 'ko': '전화번호',
    };
    return '${lbl[lang] ?? 'Phone'} ($inside)';
  }
  if (en.startsWith('World Countries (')) {
    final m = RegExp(r'\((\d+)\)').firstMatch(en);
    final n = m?.group(1) ?? '195';
    final tpl = {
      'ar': 'دول العالم ($n) • 5 قارات',
      'es': 'Países del Mundo ($n) • 5 Continentes',
      'pt': 'Países do Mundo ($n) • 5 Continentes',
      'de': 'Länder der Welt ($n) • 5 Kontinente',
      'it': 'Paesi del Mondo ($n) • 5 Continenti',
      'tr': 'Dünya Ülkeleri ($n) • 5 Kıta',
      'id': 'Negara di Dunia ($n) • 5 Benua',
      'ru': 'Страны мира ($n) • 5 континентов',
      'zh': '世界国家 ($n) • 五大洲',
      'ja': '世界の国々 ($n) • 5大陸',
      'ko': '전 세계 국가 ($n) • 5대륙',
    };
    return tpl[lang] ?? en;
  }
  if (en.startsWith('Live weather & warnings (')) {
    final inside = en.substring('Live weather & warnings ('.length, en.length - 1);
    const pref = {
      'ar': 'الطقس المباشر والتنبيهات',
      'es': 'Clima en directo y alertas',
      'pt': 'Clima ao vivo e alertas',
      'de': 'Live-Wetter & Warnungen',
      'it': 'Meteo in diretta e allerte',
      'tr': 'Canlı hava durumu ve uyarılar',
      'id': 'Cuaca langsung & peringatan',
      'ru': 'Погода и предупреждения',
      'zh': '实时天气与预警',
      'ja': 'ライブ天気・警報',
      'ko': '실시간 날씨 및 경보',
    };
    return '${pref[lang] ?? 'Live weather & warnings'} ($inside)';
  }
  if (en.endsWith(' districts, communes & villages individually calculated')) {
    final numStr = en.split(' ').first;
    final tpl = {
      'ar': '$numStr حيّاً وبلدية وقرية محسوبة فلكياً',
      'es': '$numStr barrios, municipios y pueblos calculados individualmente',
      'pt': '$numStr bairros, municípios e vilas calculados individualmente',
      'de': '$numStr Bezirke, Gemeinden & Orte einzeln berechnet',
      'it': '$numStr quartieri, comuni e paesi calcolati individualmente',
      'tr': '$numStr mahalle, ilçe ve köy tek tek hesaplandı',
      'id': '$numStr distrik, kecamatan & desa dihitung satu per satu',
      'ru': '$numStr районов и населённых пунктов рассчитано',
      'zh': '已逐一计算 $numStr 个街区与城镇',
      'ja': '$numStr 地区・市区町村を個別計算済み',
      'ko': '$numStr개 구역 및 마을 개별 계산 완료',
    };
    return tpl[lang] ?? en;
  }
  if (en.startsWith('E.g. ') && en.contains(', any village or district in ')) {
    final parts = en.substring(5).split(', any village or district in ');
    final city = parts[0];
    final ctry = parts.length > 1 ? parts[1].replaceAll('…', '') : '';
    final tpl = {
      'ar': 'مثال: $city أو أي قرية أو حي في $ctry…',
      'es': 'Ej.: $city, cualquier pueblo o barrio en $ctry…',
      'pt': 'Ex.: $city, qualquer vila ou bairro em $ctry…',
      'de': 'Z. B. $city, ein Ort oder Bezirk in $ctry…',
      'it': 'Es.: $city, qualsiasi paese o quartiere in $ctry…',
      'tr': 'Örn: $city, $ctry içinde herhangi bir köy veya mahalle…',
      'id': 'Mis: $city, desa atau distrik mana pun di $ctry…',
      'ru': 'Напр.: $city, любой город или район ($ctry)…',
      'zh': '例如：$city，或 $ctry 的任意城镇街区…',
      'ja': '例：$city、または$ctryの任意の地域…',
      'ko': '예: $city, $ctry의 모든 마을 또는 구역…',
    };
    return tpl[lang] ?? en;
  }

  return en;
}

/// Traduit les verdicts, phases lunaires et badges renvoyés par l'API astronomique dans les 13 langues.
String translateAstroText(String lang, String text) {
  if (lang == 'fr' || lang == 'en' || text.isEmpty) return text;
  const exactMap = <String, Map<String, String>>{
    // Phases lunaires
    'New Moon': {'ar': 'المحاق (قمر جديد)', 'es': 'Luna nueva', 'pt': 'Lua nova', 'de': 'Neumond', 'it': 'Luna nuova', 'tr': 'Yeni Ay', 'id': 'Bulan Baru', 'ru': 'Новолуние', 'zh': '新月', 'ja': '新月', 'ko': '신월'},
    'Waxing Crescent': {'ar': 'هلال متزايد', 'es': 'Creciente iluminante', 'pt': 'Lua crescente', 'de': 'Zunehmende Sichel', 'it': 'Luna crescente', 'tr': 'Hilal (Büyüyen)', 'id': 'Bulan Sabit Awal', 'ru': 'Растущий серп', 'zh': '蛾眉月', 'ja': '三日月', 'ko': '초승달'},
    'First Quarter': {'ar': 'التربيع الأول', 'es': 'Cuarto creciente', 'pt': 'Quarto crescente', 'de': 'Erstes Viertel', 'it': 'Primo quarto', 'tr': 'İlk Dördün', 'id': 'Kuartal Pertama', 'ru': 'Первая четверть', 'zh': '上弦月', 'ja': '上弦の月', 'ko': '상현달'},
    'Waxing Gibbous': {'ar': 'أحدب متزايد', 'es': 'Gibosa creciente', 'pt': 'Gibosa crescente', 'de': 'Zunehmender Mond', 'it': 'Gibbosa crescente', 'tr': 'Şişkin Ay', 'id': 'Cembung Awal', 'ru': 'Растущая Луна', 'zh': '盈凸月', 'ja': '十三夜月', 'ko': '상현망간의 달'},
    'Full Moon': {'ar': 'البدر المكتمل', 'es': 'Luna llena', 'pt': 'Lua cheia', 'de': 'Vollmond', 'it': 'Luna piena', 'tr': 'Dolunay', 'id': 'Bulan Purnama', 'ru': 'Полнолуние', 'zh': '满月', 'ja': '満月', 'ko': '보름달'},
    'Waning Gibbous': {'ar': 'أحدب متناقص', 'es': 'Gibosa menguante', 'pt': 'Gibosa minguante', 'de': 'Abnehmender Mond', 'it': 'Gibbosa calante', 'tr': 'Küçülen Şişkin Ay', 'id': 'Cembung Akhir', 'ru': 'Убывающая Луна', 'zh': '亏凸月', 'ja': '更待月', 'ko': '하현망간의 달'},
    'Last Quarter': {'ar': 'التربيع الأخير', 'es': 'Cuarto menguante', 'pt': 'Quarto minguante', 'de': 'Letztes Viertel', 'it': 'Ultimo quarto', 'tr': 'Son Dördün', 'id': 'Kuartal Akhir', 'ru': 'Последняя четверть', 'zh': '下弦月', 'ja': '下弦の月', 'ko': '하현달'},
    'Waning Crescent': {'ar': 'هلال آخر الشهر', 'es': 'Creciente menguante', 'pt': 'Lua minguante', 'de': 'Abnehmende Sichel', 'it': 'Luna calante', 'tr': 'Son Hilal', 'id': 'Bulan Sabit Akhir', 'ru': 'Стареющий серп', 'zh': '残月', 'ja': '有明の月', 'ko': '그믐달'},
    // Verdicts & Badges
    'Visible to the naked eye': {'ar': 'مرئي بالعين المجردة', 'es': 'Visible a simple vista', 'pt': 'Visível a olho nu', 'de': 'Mit bloßem Auge sichtbar', 'it': 'Visibile a occhio nudo', 'tr': 'Çıplak gözle görülebilir', 'id': 'Terlihat dengan mata telanjang', 'ru': 'Виден невооружённым глазом', 'zh': '肉眼可见', 'ja': '肉眼で観測可能', 'ko': '육안으로 관측 가능'},
    'Binoculars recommended, naked eye possible': {'ar': 'ينصح بالمنظار، العين المجردة ممكنة', 'es': 'Binoculares recomendados, ojo posible', 'pt': 'Binóculos recomendados, olho nu possível', 'de': 'Fernglas empfohlen, bloßes Auge möglich', 'it': 'Binocolo consigliato, occhio possibile', 'tr': 'Dürbün önerilir, çıplak göz olası', 'id': 'Disarankan teropong, mata telanjang mungkin', 'ru': 'Рекомендуется бинокль', 'zh': '建议用双筒望远镜，肉眼可能可见', 'ja': '双眼鏡推奨・肉眼でも可能', 'ko': '쌍안경 권장, 육안 가능'},
    'Optical instruments only': {'ar': 'بالتلسكوب والأجهزة البصرية فقط', 'es': 'Solo con instrumentos ópticos', 'pt': 'Apenas com instrumentos ópticos', 'de': 'Nur mit optischen Geräten', 'it': 'Solo con strumenti ottici', 'tr': 'Yalnızca optik cihazlarla', 'id': 'Hanya dengan alat optik', 'ru': 'Только с оптикой', 'zh': '仅限光学仪器观测', 'ja': '望遠鏡等のみ観測可能', 'ko': '광학 기기로만 가능'},
    'Not visible': {'ar': 'غير مرئي', 'es': 'No visible', 'pt': 'Não visível', 'de': 'Nicht sichtbar', 'it': 'Non visibile', 'tr': 'Görünmez', 'id': 'Tidak terlihat', 'ru': 'Не виден', 'zh': '不可见', 'ja': '観測不可', 'ko': '관측 불가'},
    'MOON PRESENT IN THE SKY TONIGHT': {'ar': 'القمر موجود في السماء الليلة', 'es': 'LUNA PRESENTE EN EL CIELO ESTA NOCHE', 'pt': 'LUA PRESENTE NO CÉU ESTA NOITE', 'de': 'MOND HEUTE NACHT AM HIMMEL', 'it': 'LUNA PRESENTE IN CIELO STASERA', 'tr': 'AY BU GECE GÖKYÜZÜNDE', 'id': 'BULAN TAMPAK DI LANGIT MALAM INI', 'ru': 'ЛУНА ВИДНА В НЕБЕ СЕГОДНЯ НОЧЬЮ', 'zh': '今晚天空可见月亮', 'ja': '今夜、空に月が見えます', 'ko': '오늘 밤 하늘에 달이 뜹니다'},
    'MOON ABSENT FROM THE SKY TONIGHT': {'ar': 'القمر غائب عن السماء الليلة', 'es': 'LUNA AUSENTE DEL CIELO ESTA NOCHE', 'pt': 'LUA AUSENTE DO CÉU ESTA NOITE', 'de': 'MOND HEUTE NACHT NICHT SICHTBAR', 'it': 'LUNA ASSENTE DAL CIELO STASERA', 'tr': 'AY BU GECE GÖKYÜZÜNDE YOK', 'id': 'BULAN TIDAK TAMPAK MALAM INI', 'ru': 'ЛУНА ОТСУТСТВУЕТ СЕГОДНЯ НОЧЬЮ', 'zh': '今晚天空无月', 'ja': '今夜は月が見えません', 'ko': '오늘 밤 하늘에 달이 없습니다'},
    'CRESCENT VISIBLE TO THE NAKED EYE': {'ar': 'الهلال مرئي بالعين المجردة', 'es': 'CRECIENTE VISIBLE A SIMPLE VISTA', 'pt': 'CRESCENTE VISÍVEL A OLHO NU', 'de': 'MONDSICHEL MIT BLOSSEM AUGE SICHTBAR', 'it': 'FALCE VISIBILE A OCCHIO NUDO', 'tr': 'HİLAL ÇIPLAK GÖZLE GÖRÜLEBİLİR', 'id': 'HILAL TERLIHAT MATA TELANJANG', 'ru': 'СЕРП ВИДЕН НЕВООРУЖЁННЫМ ГЛАЗОМ', 'zh': '肉眼可见新月', 'ja': '三日月が肉眼で見えます', 'ko': '초승달 육안 관측 가능'},
    'CRESCENT NOT VISIBLE TONIGHT': {'ar': 'الهلال غير مرئي الليلة', 'es': 'CRECIENTE NO VISIBLE ESTA NOCHE', 'pt': 'CRESCENTE NÃO VISÍVEL HOJE', 'de': 'MONDSICHEL HEUTE NICHT SICHTBAR', 'it': 'FALCE NON VISIBILE STASERA', 'tr': 'HİLAL BU GECE GÖRÜNMEZ', 'id': 'HILAL TIDAK TERLIHAT MALAM INI', 'ru': 'СЕРП НЕ ВИДЕН СЕГОДНЯ', 'zh': '今晚新月不可见', 'ja': '今夜は新月観測不可', 'ko': '오늘 밤 초승달 관측 불가'},
  };
  return exactMap[text]?[lang] ?? text;
}

/// Formate le guidage Qibla par repère réel du quartier dans les 13 langues mondiales.
String translateQiblaPoiGuidance(String lang, String icon, String name, int distM, double deltaDeg) {
  final l = lang.toLowerCase();
  if (deltaDeg.abs() <= 20.0) {
    final map = {
      'fr': 'Depuis votre position, votre Qibla est en direction de $icon $name (à $distM m)',
      'en': 'From your position, your Qibla is directly toward $icon $name ($distM m away)',
      'ar': 'من موقعك الحالي، اتجاه القبلة مباشرة نحو $icon $name (على بُعد $distM م)',
      'es': 'Desde tu posición, la Qibla está en dirección a $icon $name (a $distM m)',
      'pt': 'Da sua posição, a Qibla está na direção de $icon $name (a $distM m)',
      'de': 'Von Ihrem Standort aus zeigt die Qibla Richtung $icon $name ($distM m)',
      'it': 'Dalla tua posizione, la Qibla è in direzione di $icon $name (a $distM m)',
      'tr': 'Konumunuzdan Kıble doğrudan $icon $name yönündedir ($distM m)',
      'id': 'Dari posisi Anda, arah Kiblat lurus menuju $icon $name ($distM m)',
      'ru': 'От вашего места Кибла направлена к $icon $name ($distM м)',
      'zh': '从您当前位置出发，麦加朝向正对 $icon $name（距 $distM 米）',
      'ja': '現在地からのキブラは $icon $name（${distM}m先）の方向です',
      'ko': '현재 위치에서 키블라는 $icon $name(${distM}m) 방향입니다',
    };
    return map[l] ?? map['en']!;
  }
  if (deltaDeg > 0) {
    final map = {
      'fr': 'Regardez vers $icon $name ($distM m) : votre Qibla est à sa gauche',
      'en': 'Look toward $icon $name ($distM m): your Qibla is to its left',
      'ar': 'انظر باتجاه $icon $name ($distM م): القبلة إلى يساره',
      'es': 'Mira hacia $icon $name ($distM m): la Qibla está a su izquierda',
      'pt': 'Olhe para $icon $name ($distM m): a Qibla está à esquerda',
      'de': 'Schauen Sie Richtung $icon $name ($distM m): die Qibla liegt links davon',
      'it': 'Guarda verso $icon $name ($distM m): la Qibla è alla sua sinistra',
      'tr': '$icon $name ($distM m) yönüne bakın: Kıble solundadır',
      'id': 'Hadap ke $icon $name ($distM m): Kiblat berada di sebelah kirinya',
      'ru': 'Посмотрите на $icon $name ($distM м): Кибла левее',
      'zh': '面向 $icon $name（$distM米）：朝向在其左侧',
      'ja': '$icon $name（${distM}m）を向くと、キブラは左方向です',
      'ko': '$icon $name(${distM}m)을 바라보면 키블라는 왼쪽입니다',
    };
    return map[l] ?? map['en']!;
  }
  final map = {
    'fr': 'Regardez vers $icon $name ($distM m) : votre Qibla est à sa droite',
    'en': 'Look toward $icon $name ($distM m): your Qibla is to its right',
    'ar': 'انظر باتجاه $icon $name ($distM م): القبلة إلى يمينه',
    'es': 'Mira hacia $icon $name ($distM m): la Qibla está a su derecha',
    'pt': 'Olhe para $icon $name ($distM m): a Qibla está à direita',
    'de': 'Schauen Sie Richtung $icon $name ($distM m): die Qibla liegt rechts davon',
    'it': 'Guarda verso $icon $name ($distM m): la Qibla è alla sua destra',
    'tr': '$icon $name ($distM m) yönüne bakın: Kıble sağındadır',
    'id': 'Hadap ke $icon $name ($distM m): Kiblat berada di sebelah kanannya',
    'ru': 'Посмотрите на $icon $name ($distM м): Кибла правее',
    'zh': '面向 $icon $name（$distM米）：朝向在其右侧',
    'ja': '$icon $name（${distM}m）を向くと、キブラは右方向です',
    'ko': '$icon $name(${distM}m)을 바라보면 키블라는 오른쪽입니다',
  };
  return map[l] ?? map['en']!;
}
