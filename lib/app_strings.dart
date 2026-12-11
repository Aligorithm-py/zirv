enum AppLanguage { tr, en }

class AppStrings {
  static const Map<String, Map<String, String>> values = {
    'tr': {
      'slogan': 'Daha iyi bir sen,\nmümkün.',
      'subtitle': 'Yapay zekâ destekli kişisel gelişim yol arkadaşın.',
      'start_btn': 'Başla',
      'login_btn': 'Giriş Yap',
      // 2. Ekran: AI Mentor (Ada) Sohbet
      'ada_name': 'Ada • AI Mentor',
      'ada_status': 'Çevrimiçi',
      'ada_greeting':
          'Merhaba! 👋\nBen Ada, senin kişisel gelişim yol arkadaşınım.\n\nHedeflerini birlikte planlayalım mı? Önümüzdeki 6 ayda neleri değiştirmek istiyorsun?',
      'input_hint': 'Hedeflerini yaz...',
      'view_plan_btn': 'Planımı Gör ve Başla',
      'chip_1': 'Daha fit olmak ve düzenli spor yapmak',
      'chip_2': 'İngilizcemi geliştirmek ve kitap okumak',
      // 3. Ekran: Ana Sayfa & Alt Menü
      'nav_home': 'Ana Sayfa',
      'nav_plans': 'Planlarım',
      'nav_arena': 'Arena',
      'nav_community': 'Topluluk',
      'nav_profile': 'Profilim',
      'good_morning': 'Günaydın!',
      'morning_sub': 'Bugün hedeflerine bir adım daha yaklaşma günü. 💪',
      'daily_progress': 'Günlük İlerleme',
      'day_streak': 'Gün Seri',
      'todays_tasks': 'Bugünün Görevleri',
      'see_all': 'Tümünü Gör',
      'complete_day_btn': 'Günümü Tamamla 🎉',
      'day_completed_msg': 'Harika iş! Bugünün tüm hedeflerini tamamladın.',
      'coming_soon': 'Bu ekran bir sonraki adımda eklenecek.',
    },
    'en': {
      'slogan': 'A better you,\nis possible.',
      'subtitle': 'Your AI-powered personal growth companion.',
      'start_btn': 'Get Started',
      'login_btn': 'Log In',
      // 2. Screen: AI Mentor (Ada) Chat
      'ada_name': 'Ada • AI Mentor',
      'ada_status': 'Online',
      'ada_greeting':
          'Hello! 👋\nI am Ada, your personal growth companion.\n\nShall we plan your goals together? What would you like to change in the next 6 months?',
      'input_hint': 'Write your goals...',
      'view_plan_btn': 'View My Plan & Start',
      'chip_1': 'Get fitter and work out regularly',
      'chip_2': 'Improve my English and read more books',
      // 3. Screen: Home & Bottom Nav
      'nav_home': 'Home',
      'nav_plans': 'My Plans',
      'nav_arena': 'Arena',
      'nav_community': 'Community',
      'nav_profile': 'Profile',
      'good_morning': 'Good Morning!',
      'morning_sub': 'Today is another step closer to your goals. 💪',
      'daily_progress': 'Daily Progress',
      'day_streak': 'Day Streak',
      'todays_tasks': "Today's Tasks",
      'see_all': 'See All',
      'complete_day_btn': 'Complete My Day 🎉',
      'day_completed_msg': 'Great job! You completed all your goals for today.',
      'coming_soon': 'This screen will be added in the next step.',
    },
  };

  static String get(AppLanguage lang, String key) {
    return values[lang.name]?[key] ?? key;
  }
}