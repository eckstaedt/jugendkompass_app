import 'package:jugendkompass_app/core/localization/app_translations.dart';

/// Text of the Bible reading plans in the current app language
/// (falls back to German). `{name}` placeholders are filled from [params].
String bpText(String key, [Map<String, Object>? params]) {
  final lang = AppTranslations.currentLanguage.locale.languageCode;
  final entry = _t[key];
  var text = entry?[lang] ?? entry?['de'] ?? key;
  params?.forEach((k, v) => text = text.replaceAll('{$k}', '$v'));
  return text;
}

const Map<String, Map<String, String>> _t = {
  // ── Screens ──
  'bp_title': {
    'de': 'Bibelleseplan', 'en': 'Bible reading plan', 'ru': 'План чтения Библии',
    'es': 'Plan de lectura bíblica', 'pl': 'Plan czytania Biblii', 'tr': 'Kutsal Kitap okuma planı',
    'he': 'תוכנית קריאה בתנ״ך',
  },
  'bp_pick_title': {
    'de': 'Wähle deinen Plan', 'en': 'Choose your plan', 'ru': 'Выбери свой план',
    'es': 'Elige tu plan', 'pl': 'Wybierz swój plan', 'tr': 'Planını seç', 'he': 'בחר את התוכנית שלך',
  },
  'bp_pick_subtitle': {
    'de': 'Jeden Tag ein Stück – such dir aus, was zu dir passt.',
    'en': 'A little every day – pick what suits you.',
    'ru': 'Каждый день понемногу – выбери, что тебе подходит.',
    'es': 'Un poco cada día: elige lo que va contigo.',
    'pl': 'Każdego dnia kawałek – wybierz, co do ciebie pasuje.',
    'tr': 'Her gün biraz – sana uyanı seç.',
    'he': 'קצת בכל יום – בחר מה שמתאים לך.',
  },
  'bp_group_wholeBible': {
    'de': 'Die ganze Bibel', 'en': 'The whole Bible', 'ru': 'Вся Библия', 'es': 'Toda la Biblia',
    'pl': 'Cała Biblia', 'tr': 'Tüm Kutsal Kitap', 'he': 'כל המקרא',
  },
  'bp_group_newTestament': {
    'de': 'Neues Testament', 'en': 'New Testament', 'ru': 'Новый Завет', 'es': 'Nuevo Testamento',
    'pl': 'Nowy Testament', 'tr': 'Yeni Antlaşma', 'he': 'הברית החדשה',
  },
  'bp_group_books': {
    'de': 'Einzelne Bücher', 'en': 'Single books', 'ru': 'Отдельные книги', 'es': 'Libros sueltos',
    'pl': 'Pojedyncze księgi', 'tr': 'Tek kitaplar', 'he': 'ספרים בודדים',
  },
  'bp_group_seasons': {
    'de': 'Feste & Zeiten', 'en': 'Seasons', 'ru': 'Праздники и времена', 'es': 'Fiestas y tiempos',
    'pl': 'Święta i okresy', 'tr': 'Bayramlar ve dönemler', 'he': 'חגים ועונות',
  },
  'bp_days': {
    'de': '{n} Tage', 'en': '{n} days', 'ru': '{n} дн.', 'es': '{n} días', 'pl': '{n} dni',
    'tr': '{n} gün', 'he': '{n} ימים',
  },
  'bp_chapters': {
    'de': '{n} Kapitel', 'en': '{n} chapters', 'ru': '{n} глав', 'es': '{n} capítulos',
    'pl': '{n} rozdziałów', 'tr': '{n} bölüm', 'he': '{n} פרקים',
  },
  'bp_start': {
    'de': 'Plan starten', 'en': 'Start plan', 'ru': 'Начать план', 'es': 'Empezar plan',
    'pl': 'Rozpocznij plan', 'tr': 'Planı başlat', 'he': 'התחל תוכנית',
  },
  'bp_continue': {
    'de': 'Weiterlesen', 'en': 'Continue', 'ru': 'Продолжить', 'es': 'Continuar',
    'pl': 'Czytaj dalej', 'tr': 'Devam et', 'he': 'המשך',
  },
  'bp_restart': {
    'de': 'Neu beginnen', 'en': 'Start over', 'ru': 'Начать заново', 'es': 'Empezar de nuevo',
    'pl': 'Zacznij od nowa', 'tr': 'Baştan başla', 'he': 'התחל מחדש',
  },
  'bp_restart_confirm': {
    'de': 'Dein Fortschritt in diesem Plan wird zurückgesetzt und Tag 1 ist heute.',
    'en': 'Your progress in this plan will be reset and day 1 is today.',
    'ru': 'Твой прогресс в этом плане будет сброшен, и день 1 начнётся сегодня.',
    'es': 'Se borrará tu progreso en este plan y hoy será el día 1.',
    'pl': 'Twój postęp w tym planie zostanie wyzerowany, a dzień 1 to dziś.',
    'tr': 'Bu plandaki ilerlemen sıfırlanır ve 1. gün bugün olur.',
    'he': 'ההתקדמות שלך בתוכנית תאופס והיום יהיה יום 1.',
  },
  'bp_switch': {
    'de': 'Plan wechseln', 'en': 'Change plan', 'ru': 'Сменить план', 'es': 'Cambiar de plan',
    'pl': 'Zmień plan', 'tr': 'Planı değiştir', 'he': 'החלף תוכנית',
  },
  'bp_active': {
    'de': 'Aktuell', 'en': 'Current', 'ru': 'Текущий', 'es': 'Actual', 'pl': 'Obecny',
    'tr': 'Şu anki', 'he': 'נוכחי',
  },
  'bp_started_percent': {
    'de': 'Angefangen · {p} %', 'en': 'Started · {p}%', 'ru': 'Начат · {p} %',
    'es': 'Empezado · {p} %', 'pl': 'Rozpoczęty · {p}%', 'tr': 'Başlandı · %{p}',
    'he': 'התחלת · {p}%',
  },
  'bp_cancel': {
    'de': 'Abbrechen', 'en': 'Cancel', 'ru': 'Отмена', 'es': 'Cancelar', 'pl': 'Anuluj',
    'tr': 'Vazgeç', 'he': 'ביטול',
  },
  'bp_day_of': {
    'de': 'Tag {day} von {total}', 'en': 'Day {day} of {total}', 'ru': 'День {day} из {total}',
    'es': 'Día {day} de {total}', 'pl': 'Dzień {day} z {total}', 'tr': '{total} günün {day}. günü',
    'he': 'יום {day} מתוך {total}',
  },
  'bp_today': {
    'de': 'Heute', 'en': 'Today', 'ru': 'Сегодня', 'es': 'Hoy', 'pl': 'Dziś', 'tr': 'Bugün',
    'he': 'היום',
  },
  'bp_jump_today': {
    'de': 'Zu heute', 'en': 'Go to today', 'ru': 'К сегодняшнему', 'es': 'Ir a hoy',
    'pl': 'Do dziś', 'tr': 'Bugüne git', 'he': 'להיום',
  },
  'bp_progress': {
    'de': '{done} von {total} Tagen gelesen', 'en': '{done} of {total} days read',
    'ru': 'Прочитано дней: {done} из {total}', 'es': '{done} de {total} días leídos',
    'pl': 'Przeczytano {done} z {total} dni', 'tr': '{total} günün {done} günü okundu',
    'he': 'נקראו {done} מתוך {total} ימים',
  },
  'bp_key_verse': {
    'de': 'Schlüsselvers', 'en': 'Key verse', 'ru': 'Ключевой стих', 'es': 'Versículo clave',
    'pl': 'Werset kluczowy', 'tr': 'Anahtar ayet', 'he': 'פסוק מפתח',
  },
  'bp_from_reading': {
    'de': 'Aus der heutigen Bibellese', 'en': 'From today’s reading', 'ru': 'Из сегодняшнего чтения',
    'es': 'De la lectura de hoy', 'pl': 'Z dzisiejszego czytania', 'tr': 'Bugünkü okumadan',
    'he': 'מהקריאה של היום',
  },
  'bp_mark_all': {
    'de': 'Alles gelesen', 'en': 'All read', 'ru': 'Всё прочитано', 'es': 'Todo leído',
    'pl': 'Wszystko przeczytane', 'tr': 'Hepsi okundu', 'he': 'הכול נקרא',
  },
  'bp_read': {
    'de': 'Lesen', 'en': 'Read', 'ru': 'Читать', 'es': 'Leer', 'pl': 'Czytaj', 'tr': 'Oku',
    'he': 'קרא',
  },
  'bp_day_done': {
    'de': 'Tag {day} geschafft!', 'en': 'Day {day} done!', 'ru': 'День {day} пройден!',
    'es': '¡Día {day} logrado!', 'pl': 'Dzień {day} zaliczony!', 'tr': '{day}. gün tamam!',
    'he': 'יום {day} הושלם!',
  },
  'bp_day_done_sub': {
    'de': 'Stark, dass du drangeblieben bist.', 'en': 'Great that you kept at it.',
    'ru': 'Здорово, что ты не сдаёшься.', 'es': 'Genial que sigas constante.',
    'pl': 'Super, że wytrwałeś.', 'tr': 'Devam etmen harika.', 'he': 'כל הכבוד שהתמדת.',
  },
  'bp_plan_done': {
    'de': 'Plan geschafft!', 'en': 'Plan completed!', 'ru': 'План завершён!',
    'es': '¡Plan completado!', 'pl': 'Plan ukończony!', 'tr': 'Plan tamamlandı!',
    'he': 'התוכנית הושלמה!',
  },
  'bp_plan_done_sub': {
    'de': 'Du hast jeden Tag dieses Plans gelesen.', 'en': 'You read every day of this plan.',
    'ru': 'Ты прочитал каждый день этого плана.', 'es': 'Has leído cada día de este plan.',
    'pl': 'Przeczytałeś każdy dzień tego planu.', 'tr': 'Bu planın her gününü okudun.',
    'he': 'קראת כל יום בתוכנית הזו.',
  },
  'bp_favorites': {
    'de': 'Lieblingsverse', 'en': 'Favourite verses', 'ru': 'Любимые стихи',
    'es': 'Versículos favoritos', 'pl': 'Ulubione wersety', 'tr': 'Favori ayetler',
    'he': 'פסוקים אהובים',
  },
  'bp_favorites_empty': {
    'de': 'Tippe beim Lesen auf einen Vers, der dich anspricht – er landet hier und unter „Gespeichert“.',
    'en': 'Tap a verse that speaks to you while reading – it lands here and under “Saved”.',
    'ru': 'Нажми на стих, который тебя тронул, – он появится здесь и в «Сохранённом».',
    'es': 'Toca un versículo que te hable mientras lees: aparecerá aquí y en «Guardado».',
    'pl': 'Stuknij werset, który cię porusza – trafi tutaj i do „Zapisanych”.',
    'tr': 'Okurken sana dokunan bir ayete dokun – burada ve “Kaydedilenler”de görünür.',
    'he': 'הקש על פסוק שנוגע בך בזמן הקריאה – הוא יופיע כאן וב„שמורים“.',
  },
  'bp_add_verse': {
    'de': 'Vers hinzufügen', 'en': 'Add verse', 'ru': 'Добавить стих', 'es': 'Añadir versículo',
    'pl': 'Dodaj werset', 'tr': 'Ayet ekle', 'he': 'הוסף פסוק',
  },
  'bp_choose_book': {
    'de': 'Buch wählen', 'en': 'Choose book', 'ru': 'Выбери книгу', 'es': 'Elige libro',
    'pl': 'Wybierz księgę', 'tr': 'Kitap seç', 'he': 'בחר ספר',
  },
  'bp_choose_chapter': {
    'de': 'Kapitel wählen', 'en': 'Choose chapter', 'ru': 'Выбери главу', 'es': 'Elige capítulo',
    'pl': 'Wybierz rozdział', 'tr': 'Bölüm seç', 'he': 'בחר פרק',
  },
  'bp_tap_verse': {
    'de': 'Tippe auf einen Vers, um ihn als Lieblingsvers zu speichern.',
    'en': 'Tap a verse to save it as a favourite.',
    'ru': 'Нажми на стих, чтобы сохранить его как любимый.',
    'es': 'Toca un versículo para guardarlo como favorito.',
    'pl': 'Stuknij werset, aby zapisać go jako ulubiony.',
    'tr': 'Favori olarak kaydetmek için bir ayete dokun.',
    'he': 'הקש על פסוק כדי לשמור אותו כאהוב.',
  },
  'bp_verse_saved': {
    'de': 'Lieblingsvers gespeichert', 'en': 'Favourite verse saved', 'ru': 'Стих сохранён',
    'es': 'Versículo guardado', 'pl': 'Werset zapisany', 'tr': 'Ayet kaydedildi',
    'he': 'הפסוק נשמר',
  },
  'bp_verse_removed': {
    'de': 'Lieblingsvers entfernt', 'en': 'Favourite verse removed', 'ru': 'Стих удалён',
    'es': 'Versículo eliminado', 'pl': 'Werset usunięty', 'tr': 'Ayet kaldırıldı',
    'he': 'הפסוק הוסר',
  },
  'bp_load_error': {
    'de': 'Der Text konnte nicht geladen werden.', 'en': 'The text could not be loaded.',
    'ru': 'Не удалось загрузить текст.', 'es': 'No se pudo cargar el texto.',
    'pl': 'Nie udało się wczytać tekstu.', 'tr': 'Metin yüklenemedi.', 'he': 'לא ניתן לטעון את הטקסט.',
  },
  'bp_retry': {
    'de': 'Erneut versuchen', 'en': 'Try again', 'ru': 'Повторить', 'es': 'Reintentar',
    'pl': 'Spróbuj ponownie', 'tr': 'Tekrar dene', 'he': 'נסה שוב',
  },
  'bp_reminder': {
    'de': 'Tägliche Erinnerung', 'en': 'Daily reminder', 'ru': 'Ежедневное напоминание',
    'es': 'Recordatorio diario', 'pl': 'Codzienne przypomnienie', 'tr': 'Günlük hatırlatma',
    'he': 'תזכורת יומית',
  },
  'bp_reminder_at': {
    'de': 'Um {time} Uhr', 'en': 'At {time}', 'ru': 'В {time}', 'es': 'A las {time}',
    'pl': 'O {time}', 'tr': 'Saat {time}', 'he': 'בשעה {time}',
  },
  'bp_reminder_off': {
    'de': 'Aus', 'en': 'Off', 'ru': 'Выкл.', 'es': 'Desactivado', 'pl': 'Wyłączone',
    'tr': 'Kapalı', 'he': 'כבוי',
  },
  'bp_reminder_denied': {
    'de': 'Bitte erlaube Mitteilungen in den Einstellungen deines Handys.',
    'en': 'Please allow notifications in your phone’s settings.',
    'ru': 'Разреши уведомления в настройках телефона.',
    'es': 'Permite las notificaciones en los ajustes del móvil.',
    'pl': 'Zezwól na powiadomienia w ustawieniach telefonu.',
    'tr': 'Lütfen telefon ayarlarından bildirimlere izin ver.',
    'he': 'אנא אפשר התראות בהגדרות הטלפון.',
  },
  'bp_push_body': {
    'de': 'Tag {day} von {total}: {reading}', 'en': 'Day {day} of {total}: {reading}',
    'ru': 'День {day} из {total}: {reading}', 'es': 'Día {day} de {total}: {reading}',
    'pl': 'Dzień {day} z {total}: {reading}', 'tr': '{day}/{total}. gün: {reading}',
    'he': 'יום {day} מתוך {total}: {reading}',
  },
  'bp_verse_label': {
    'de': 'Vers', 'en': 'Verse', 'ru': 'Стих', 'es': 'Versículo', 'pl': 'Werset', 'tr': 'Ayet',
    'he': 'פסוק',
  },
  'bp_translation': {
    'de': 'Text: {name}', 'en': 'Text: {name}', 'ru': 'Текст: {name}', 'es': 'Texto: {name}',
    'pl': 'Tekst: {name}', 'tr': 'Metin: {name}', 'he': 'טקסט: {name}',
  },

  'bp_filter_all': {
    'de': 'Alle', 'en': 'All', 'ru': 'Все', 'es': 'Todos', 'pl': 'Wszystkie', 'tr': 'Tümü', 'he': 'הכול',
  },
  'bp_per_day': {
    'de': '{n} Kapitel pro Tag', 'en': '{n} chapters a day', 'ru': '{n} глав в день', 'es': '{n} capítulos al día', 'pl': '{n} rozdziały dziennie', 'tr': 'Günde {n} bölüm', 'he': '{n} פרקים ביום',
  },
  'bp_per_day_one': {
    'de': '1 Kapitel pro Tag', 'en': '1 chapter a day', 'ru': '1 глава в день', 'es': '1 capítulo al día', 'pl': '1 rozdział dziennie', 'tr': 'Günde 1 bölüm', 'he': 'פרק אחד ביום',
  },
  'bp_featured': {
    'de': 'Empfohlen', 'en': 'Recommended', 'ru': 'Рекомендуем', 'es': 'Recomendado', 'pl': 'Polecane', 'tr': 'Önerilen', 'he': 'מומלץ',
  },
  'bp_featured_advent': {
    'de': 'Jetzt im Advent', 'en': 'Now in Advent', 'ru': 'Сейчас, в Адвент', 'es': 'Ahora en Adviento', 'pl': 'Teraz w Adwencie', 'tr': 'Şimdi Advent’te', 'he': 'עכשיו באדוונט',
  },
  'bp_settings': {
    'de': 'Einstellungen', 'en': 'Settings', 'ru': 'Настройки', 'es': 'Ajustes', 'pl': 'Ustawienia', 'tr': 'Ayarlar', 'he': 'הגדרות',
  },
  'bp_translation_title': {
    'de': 'Bibelübersetzung', 'en': 'Bible translation', 'ru': 'Перевод Библии', 'es': 'Traducción de la Biblia', 'pl': 'Przekład Biblii', 'tr': 'Kutsal Kitap çevirisi', 'he': 'תרגום המקרא',
  },
  'bp_show_all': {
    'de': 'Alle anzeigen ({n})', 'en': 'Show all ({n})', 'ru': 'Показать все ({n})', 'es': 'Ver todos ({n})', 'pl': 'Pokaż wszystkie ({n})', 'tr': 'Tümünü göster ({n})', 'he': 'הצג הכול ({n})',
  },
  'bp_first_days': {
    'de': 'So startet der Plan', 'en': 'How the plan starts', 'ru': 'Начало плана', 'es': 'Así empieza el plan', 'pl': 'Tak zaczyna się plan', 'tr': 'Plan böyle başlıyor', 'he': 'כך התוכנית מתחילה',
  },
  'bp_stat_days': {
    'de': 'Tage', 'en': 'days', 'ru': 'дней', 'es': 'días', 'pl': 'dni', 'tr': 'gün', 'he': 'ימים',
  },
  'bp_stat_chapters': {
    'de': 'Kapitel', 'en': 'chapters', 'ru': 'глав', 'es': 'capítulos', 'pl': 'rozdziałów', 'tr': 'bölüm', 'he': 'פרקים',
  },
  'bp_stat_per_day': {
    'de': 'pro Tag', 'en': 'a day', 'ru': 'в день', 'es': 'al día', 'pl': 'dziennie', 'tr': 'günde', 'he': 'ביום',
  },
  'bp_reading': {
    'de': 'Lesung', 'en': 'Reading', 'ru': 'Чтение', 'es': 'Lectura', 'pl': 'Czytanie', 'tr': 'Okuma', 'he': 'קריאה',
  },
  'bp_percent_read': {
    'de': '{p} % gelesen', 'en': '{p}% read', 'ru': '{p} % прочитано', 'es': '{p} % leído', 'pl': '{p}% przeczytane', 'tr': '%{p} okundu', 'he': '{p}% נקרא',
  },

  'bp_bibleserver': {
    'de': 'In Schlachter 2000 auf bibleserver.com lesen', 'en': 'Read in the ESV on bibleserver.com', 'ru': 'Читать в НРП на bibleserver.com', 'es': 'Leer en bibleserver.com', 'pl': 'Czytaj na bibleserver.com', 'tr': 'bibleserver.com’da oku', 'he': 'קרא ב-bibleserver.com',
  },
  'bp_show_favorites': {
    'de': 'Lieblingsverse', 'en': 'Favourite verses', 'ru': 'Любимые стихи', 'es': 'Versículos favoritos', 'pl': 'Ulubione wersety', 'tr': 'Favori ayetler', 'he': 'פסוקים אהובים',
  },
  'bp_show_favorites_sub': {
    'de': 'Herz am Schlüsselvers, Liste und Speichern per Tipp', 'en': 'Heart on the key verse, list and tap to save', 'ru': 'Сердечко у ключевого стиха, список и сохранение касанием', 'es': 'Corazón en el versículo clave, lista y guardar con un toque', 'pl': 'Serce przy kluczowym wersecie, lista i zapis dotknięciem', 'tr': 'Anahtar ayette kalp, liste ve dokunarak kaydetme', 'he': 'לב בפסוק המפתח, רשימה ושמירה בהקשה',
  },

  // ── Plans ──
  'bp_bible_year_title': {
    'de': 'Die Bibel in einem Jahr', 'en': 'The Bible in a year', 'ru': 'Библия за год',
    'es': 'La Biblia en un año', 'pl': 'Biblia w rok', 'tr': 'Bir yılda Kutsal Kitap',
    'he': 'המקרא בשנה',
  },
  'bp_bible_year_desc': {
    'de': 'Von 1. Mose bis Offenbarung – der Reihe nach, gut 3 Kapitel am Tag.',
    'en': 'Genesis to Revelation in order – about 3 chapters a day.',
    'ru': 'От Бытия до Откровения по порядку – около 3 глав в день.',
    'es': 'De Génesis a Apocalipsis en orden: unos 3 capítulos al día.',
    'pl': 'Od Rodzaju do Apokalipsy po kolei – ok. 3 rozdziały dziennie.',
    'tr': 'Yaratılış’tan Vahiy’e sırayla – günde yaklaşık 3 bölüm.',
    'he': 'מבראשית ועד ההתגלות לפי הסדר – כ-3 פרקים ביום.',
  },
  'bp_bible_chrono_title': {
    'de': 'Die Bibel chronologisch', 'en': 'The Bible chronologically',
    'ru': 'Библия в хронологическом порядке', 'es': 'La Biblia en orden cronológico',
    'pl': 'Biblia chronologicznie', 'tr': 'Kronolojik Kutsal Kitap', 'he': 'המקרא לפי סדר הזמנים',
  },
  'bp_bible_chrono_desc': {
    'de': 'In einem Jahr durch die Bibel – in der Reihenfolge, in der alles passiert ist.',
    'en': 'Through the Bible in a year – in the order things happened.',
    'ru': 'Библия за год – в том порядке, в котором всё происходило.',
    'es': 'La Biblia en un año, en el orden en que sucedió todo.',
    'pl': 'Przez Biblię w rok – w kolejności, w jakiej wszystko się wydarzyło.',
    'tr': 'Bir yılda Kutsal Kitap – olayların yaşandığı sırayla.',
    'he': 'המקרא בשנה – לפי הסדר שבו הדברים קרו.',
  },
  'bp_bible_mixed_title': {
    'de': 'Die Bibel gemischt', 'en': 'The Bible mixed', 'ru': 'Библия вперемешку',
    'es': 'La Biblia variada', 'pl': 'Biblia na przemian', 'tr': 'Karışık Kutsal Kitap',
    'he': 'המקרא בשילוב',
  },
  'bp_bible_mixed_desc': {
    'de': 'In einem Jahr – jeden Tag Altes Testament, Psalmen oder Sprüche und Neues Testament.',
    'en': 'In a year – every day Old Testament, Psalms or Proverbs and New Testament.',
    'ru': 'За год – каждый день Ветхий Завет, Псалмы или Притчи и Новый Завет.',
    'es': 'En un año: cada día Antiguo Testamento, Salmos o Proverbios y Nuevo Testamento.',
    'pl': 'W rok – codziennie Stary Testament, Psalmy lub Przysłowia i Nowy Testament.',
    'tr': 'Bir yılda – her gün Eski Antlaşma, Mezmurlar ya da Özdeyişler ve Yeni Antlaşma.',
    'he': 'בשנה – בכל יום תנ״ך, תהלים או משלי וברית חדשה.',
  },
  'bp_bible_2years_title': {
    'de': 'Die Bibel in zwei Jahren', 'en': 'The Bible in two years', 'ru': 'Библия за два года',
    'es': 'La Biblia en dos años', 'pl': 'Biblia w dwa lata', 'tr': 'İki yılda Kutsal Kitap',
    'he': 'המקרא בשנתיים',
  },
  'bp_bible_2years_desc': {
    'de': 'Die ganze Bibel in entspanntem Tempo – knapp 2 Kapitel am Tag.',
    'en': 'The whole Bible at a relaxed pace – under 2 chapters a day.',
    'ru': 'Вся Библия в спокойном темпе – меньше 2 глав в день.',
    'es': 'Toda la Biblia a un ritmo tranquilo: menos de 2 capítulos al día.',
    'pl': 'Cała Biblia w spokojnym tempie – niecałe 2 rozdziały dziennie.',
    'tr': 'Tüm Kutsal Kitap rahat bir tempoda – günde 2 bölümden az.',
    'he': 'כל המקרא בקצב רגוע – פחות מ-2 פרקים ביום.',
  },
  'bp_ot_year_title': {
    'de': 'Das Alte Testament in einem Jahr', 'en': 'The Old Testament in a year',
    'ru': 'Ветхий Завет за год', 'es': 'El Antiguo Testamento en un año',
    'pl': 'Stary Testament w rok', 'tr': 'Bir yılda Eski Antlaşma', 'he': 'התנ״ך בשנה',
  },
  'bp_ot_year_desc': {
    'de': 'Schöpfung, Väter, Könige und Propheten – 39 Bücher in 365 Tagen.',
    'en': 'Creation, patriarchs, kings and prophets – 39 books in 365 days.',
    'ru': 'Творение, патриархи, цари и пророки – 39 книг за 365 дней.',
    'es': 'Creación, patriarcas, reyes y profetas: 39 libros en 365 días.',
    'pl': 'Stworzenie, patriarchowie, królowie i prorocy – 39 ksiąg w 365 dni.',
    'tr': 'Yaratılış, atalar, krallar ve peygamberler – 365 günde 39 kitap.',
    'he': 'בריאה, אבות, מלכים ונביאים – 39 ספרים ב-365 ימים.',
  },
  'bp_nt_260_title': {
    'de': 'Das Neue Testament', 'en': 'The New Testament', 'ru': 'Новый Завет',
    'es': 'El Nuevo Testamento', 'pl': 'Nowy Testament', 'tr': 'Yeni Antlaşma', 'he': 'הברית החדשה',
  },
  'bp_nt_260_desc': {
    'de': 'Ein Kapitel am Tag – 260 Tage durch das ganze Neue Testament.',
    'en': 'One chapter a day – 260 days through the whole New Testament.',
    'ru': 'Одна глава в день – 260 дней по всему Новому Завету.',
    'es': 'Un capítulo al día: 260 días por todo el Nuevo Testamento.',
    'pl': 'Jeden rozdział dziennie – 260 dni przez cały Nowy Testament.',
    'tr': 'Günde bir bölüm – 260 günde tüm Yeni Antlaşma.',
    'he': 'פרק אחד ביום – 260 ימים בכל הברית החדשה.',
  },
  'bp_nt_90_title': {
    'de': 'Das Neue Testament in 90 Tagen', 'en': 'The New Testament in 90 days',
    'ru': 'Новый Завет за 90 дней', 'es': 'El Nuevo Testamento en 90 días',
    'pl': 'Nowy Testament w 90 dni', 'tr': '90 günde Yeni Antlaşma', 'he': 'הברית החדשה ב-90 ימים',
  },
  'bp_nt_90_desc': {
    'de': 'Die Challenge: rund 3 Kapitel am Tag, in drei Monaten durch.',
    'en': 'The challenge: about 3 chapters a day, done in three months.',
    'ru': 'Челлендж: около 3 глав в день, за три месяца.',
    'es': 'El reto: unos 3 capítulos al día, listo en tres meses.',
    'pl': 'Wyzwanie: ok. 3 rozdziały dziennie, gotowe w trzy miesiące.',
    'tr': 'Meydan okuma: günde yaklaşık 3 bölüm, üç ayda biter.',
    'he': 'האתגר: כ-3 פרקים ביום, מסיימים בשלושה חודשים.',
  },
  'bp_gospels_title': {
    'de': 'Die vier Evangelien', 'en': 'The four Gospels', 'ru': 'Четыре Евангелия',
    'es': 'Los cuatro Evangelios', 'pl': 'Cztery Ewangelie', 'tr': 'Dört İncil', 'he': 'ארבעת הבשורות',
  },
  'bp_gospels_desc': {
    'de': 'Das Leben von Jesus aus vier Blickwinkeln – ein Kapitel am Tag.',
    'en': 'The life of Jesus from four angles – one chapter a day.',
    'ru': 'Жизнь Иисуса с четырёх сторон – одна глава в день.',
    'es': 'La vida de Jesús desde cuatro miradas: un capítulo al día.',
    'pl': 'Życie Jezusa z czterech perspektyw – jeden rozdział dziennie.',
    'tr': 'İsa’nın yaşamı dört açıdan – günde bir bölüm.',
    'he': 'חיי ישוע מארבע זוויות – פרק אחד ביום.',
  },
  'bp_paul_title': {
    'de': 'Die Briefe von Paulus', 'en': 'The letters of Paul', 'ru': 'Послания Павла',
    'es': 'Las cartas de Pablo', 'pl': 'Listy Pawła', 'tr': 'Pavlus’un mektupları',
    'he': 'איגרות פאולוס',
  },
  'bp_paul_desc': {
    'de': 'Von Römer bis Philemon – Glaube ganz praktisch, ein Kapitel am Tag.',
    'en': 'Romans to Philemon – faith made practical, one chapter a day.',
    'ru': 'От Римлянам до Филимону – вера на практике, одна глава в день.',
    'es': 'De Romanos a Filemón: fe práctica, un capítulo al día.',
    'pl': 'Od Rzymian do Filemona – wiara w praktyce, jeden rozdział dziennie.',
    'tr': 'Romalılar’dan Filimon’a – pratik iman, günde bir bölüm.',
    'he': 'מהרומים ועד פילימון – אמונה מעשית, פרק אחד ביום.',
  },
  'bp_acts_title': {
    'de': 'Die Apostelgeschichte', 'en': 'The Book of Acts', 'ru': 'Деяния апостолов',
    'es': 'Hechos de los Apóstoles', 'pl': 'Dzieje Apostolskie', 'tr': 'Elçilerin İşleri',
    'he': 'מעשי השליחים',
  },
  'bp_acts_desc': {
    'de': 'Wie alles mit der Gemeinde anfing – 28 Tage voller Feuer.',
    'en': 'How the church began – 28 days full of fire.',
    'ru': 'Как всё начиналось с церковью – 28 дней огня.',
    'es': 'Cómo empezó la iglesia: 28 días llenos de fuego.',
    'pl': 'Jak zaczął się Kościół – 28 dni pełnych ognia.',
    'tr': 'Kilisenin nasıl başladığı – ateş dolu 28 gün.',
    'he': 'איך הקהילה התחילה – 28 ימים מלאי אש.',
  },
  'bp_john_title': {
    'de': 'Johannes in 21 Tagen', 'en': 'John in 21 days', 'ru': 'Иоанн за 21 день',
    'es': 'Juan en 21 días', 'pl': 'Jan w 21 dni', 'tr': '21 günde Yuhanna', 'he': 'יוחנן ב-21 ימים',
  },
  'bp_john_desc': {
    'de': 'Der perfekte Einstieg: Wer ist Jesus? Ein Kapitel am Tag.',
    'en': 'The perfect start: who is Jesus? One chapter a day.',
    'ru': 'Идеальное начало: кто такой Иисус? Одна глава в день.',
    'es': 'El inicio perfecto: ¿quién es Jesús? Un capítulo al día.',
    'pl': 'Idealny początek: kim jest Jezus? Jeden rozdział dziennie.',
    'tr': 'Mükemmel başlangıç: İsa kimdir? Günde bir bölüm.',
    'he': 'ההתחלה המושלמת: מי הוא ישוע? פרק אחד ביום.',
  },
  'bp_mark_title': {
    'de': 'Markus in 16 Tagen', 'en': 'Mark in 16 days', 'ru': 'Марк за 16 дней',
    'es': 'Marcos en 16 días', 'pl': 'Marek w 16 dni', 'tr': '16 günde Markos', 'he': 'מרקוס ב-16 ימים',
  },
  'bp_mark_desc': {
    'de': 'Das kürzeste Evangelium – schnell, direkt, voller Action.',
    'en': 'The shortest Gospel – fast, direct, full of action.',
    'ru': 'Самое короткое Евангелие – быстро, прямо, динамично.',
    'es': 'El Evangelio más corto: rápido, directo y lleno de acción.',
    'pl': 'Najkrótsza Ewangelia – szybka, bezpośrednia, pełna akcji.',
    'tr': 'En kısa İncil – hızlı, doğrudan, hareket dolu.',
    'he': 'הבשורה הקצרה ביותר – מהירה, ישירה ומלאת פעולה.',
  },
  'bp_romans_title': {
    'de': 'Römerbrief in 16 Tagen', 'en': 'Romans in 16 days', 'ru': 'Римлянам за 16 дней',
    'es': 'Romanos en 16 días', 'pl': 'List do Rzymian w 16 dni', 'tr': '16 günde Romalılar',
    'he': 'האיגרת לרומים ב-16 ימים',
  },
  'bp_romans_desc': {
    'de': 'Das Evangelium auf den Punkt gebracht – Gnade, Glaube, neues Leben.',
    'en': 'The gospel in a nutshell – grace, faith, new life.',
    'ru': 'Евангелие в сути – благодать, вера, новая жизнь.',
    'es': 'El evangelio en pocas palabras: gracia, fe, vida nueva.',
    'pl': 'Ewangelia w pigułce – łaska, wiara, nowe życie.',
    'tr': 'Özetle müjde – lütuf, iman, yeni yaşam.',
    'he': 'הבשורה בתמצית – חסד, אמונה, חיים חדשים.',
  },
  'bp_genesis_title': {
    'de': '1. Mose in 50 Tagen', 'en': 'Genesis in 50 days', 'ru': 'Бытие за 50 дней',
    'es': 'Génesis en 50 días', 'pl': 'Księga Rodzaju w 50 dni', 'tr': '50 günde Yaratılış',
    'he': 'בראשית ב-50 ימים',
  },
  'bp_genesis_desc': {
    'de': 'Wo alles beginnt: Schöpfung, Abraham, Jakob und Josef.',
    'en': 'Where it all begins: creation, Abraham, Jacob and Joseph.',
    'ru': 'С чего всё начинается: творение, Авраам, Иаков и Иосиф.',
    'es': 'Donde todo empieza: creación, Abraham, Jacob y José.',
    'pl': 'Gdzie wszystko się zaczyna: stworzenie, Abraham, Jakub i Józef.',
    'tr': 'Her şeyin başladığı yer: yaratılış, İbrahim, Yakup ve Yusuf.',
    'he': 'איפה שהכול מתחיל: בריאה, אברהם, יעקב ויוסף.',
  },
  'bp_psalms_title': {
    'de': 'Die Psalmen', 'en': 'The Psalms', 'ru': 'Псалмы', 'es': 'Los Salmos', 'pl': 'Psalmy',
    'tr': 'Mezmurlar', 'he': 'תהלים',
  },
  'bp_psalms_desc': {
    'de': 'Gebete und Lieder für jede Lebenslage – ein Psalm am Tag.',
    'en': 'Prayers and songs for every situation – one psalm a day.',
    'ru': 'Молитвы и песни на любой случай – один псалом в день.',
    'es': 'Oraciones y cantos para cada momento: un salmo al día.',
    'pl': 'Modlitwy i pieśni na każdą sytuację – jeden psalm dziennie.',
    'tr': 'Her durum için dualar ve ilahiler – günde bir mezmur.',
    'he': 'תפילות ושירים לכל מצב – מזמור אחד ביום.',
  },
  'bp_proverbs_title': {
    'de': 'Sprüche in einem Monat', 'en': 'Proverbs in a month', 'ru': 'Притчи за месяц',
    'es': 'Proverbios en un mes', 'pl': 'Przysłowia w miesiąc', 'tr': 'Bir ayda Özdeyişler',
    'he': 'משלי בחודש',
  },
  'bp_proverbs_desc': {
    'de': '31 Kapitel Weisheit für den Alltag – eins pro Tag.',
    'en': '31 chapters of everyday wisdom – one per day.',
    'ru': '31 глава мудрости на каждый день – по одной в день.',
    'es': '31 capítulos de sabiduría diaria: uno por día.',
    'pl': '31 rozdziałów mądrości na co dzień – jeden dziennie.',
    'tr': 'Günlük yaşam için 31 bölüm bilgelik – günde bir.',
    'he': '31 פרקים של חוכמה ליומיום – אחד ביום.',
  },
  'bp_wisdom_title': {
    'de': 'Die Weisheitsbücher', 'en': 'The wisdom books', 'ru': 'Книги мудрости',
    'es': 'Los libros sapienciales', 'pl': 'Księgi mądrości', 'tr': 'Bilgelik kitapları',
    'he': 'ספרי החוכמה',
  },
  'bp_wisdom_desc': {
    'de': 'Hiob, Psalmen, Sprüche, Prediger und Hoheslied in 120 Tagen.',
    'en': 'Job, Psalms, Proverbs, Ecclesiastes and Song of Songs in 120 days.',
    'ru': 'Иов, Псалмы, Притчи, Екклесиаст и Песнь песней за 120 дней.',
    'es': 'Job, Salmos, Proverbios, Eclesiastés y Cantares en 120 días.',
    'pl': 'Hiob, Psalmy, Przysłowia, Kohelet i Pieśń nad Pieśniami w 120 dni.',
    'tr': 'Eyüp, Mezmurlar, Özdeyişler, Vaiz ve Ezgiler Ezgisi 120 günde.',
    'he': 'איוב, תהלים, משלי, קהלת ושיר השירים ב-120 ימים.',
  },
  'bp_prophets_title': {
    'de': 'Die Propheten', 'en': 'The prophets', 'ru': 'Пророки', 'es': 'Los profetas',
    'pl': 'Prorocy', 'tr': 'Peygamberler', 'he': 'הנביאים',
  },
  'bp_prophets_desc': {
    'de': 'Von Jesaja bis Maleachi – Gottes Stimme in bewegten Zeiten, in 125 Tagen.',
    'en': 'Isaiah to Malachi – God’s voice in turbulent times, in 125 days.',
    'ru': 'От Исаии до Малахии – голос Бога в бурные времена, за 125 дней.',
    'es': 'De Isaías a Malaquías: la voz de Dios en tiempos agitados, en 125 días.',
    'pl': 'Od Izajasza do Malachiasza – głos Boga w burzliwych czasach, w 125 dni.',
    'tr': 'Yeşaya’dan Malaki’ye – çalkantılı zamanlarda Tanrı’nın sesi, 125 günde.',
    'he': 'מישעיהו ועד מלאכי – קול אלוהים בזמנים סוערים, ב-125 ימים.',
  },
  'bp_advent_title': {
    'de': 'Weihnachtskalender', 'en': 'Christmas calendar', 'ru': 'Рождественский календарь',
    'es': 'Calendario de Navidad', 'pl': 'Kalendarz bożonarodzeniowy', 'tr': 'Noel takvimi',
    'he': 'לוח חג המולד',
  },
  'bp_advent_desc': {
    'de': 'Lukas 1–24: vom 1. bis 24. Dezember jeden Tag ein Kapitel bis Heiligabend.',
    'en': 'Luke 1–24: one chapter a day from 1 to 24 December, up to Christmas Eve.',
    'ru': 'Лука 1–24: с 1 по 24 декабря по главе в день до Сочельника.',
    'es': 'Lucas 1–24: un capítulo al día del 1 al 24 de diciembre, hasta Nochebuena.',
    'pl': 'Łukasz 1–24: od 1 do 24 grudnia codziennie rozdział aż do Wigilii.',
    'tr': 'Luka 1–24: 1–24 Aralık arası her gün bir bölüm, Noel arifesine kadar.',
    'he': 'לוקס 1–24: פרק בכל יום מ-1 עד 24 בדצמבר, עד ערב חג המולד.',
  },
  'bp_easter_title': {
    'de': 'Passion & Ostern', 'en': 'Passion & Easter', 'ru': 'Страсти и Пасха',
    'es': 'Pasión y Pascua', 'pl': 'Męka i Wielkanoc', 'tr': 'Çile ve Paskalya',
    'he': 'הצליבה והתחייה',
  },
  'bp_easter_desc': {
    'de': 'Leiden, Tod und Auferstehung von Jesus in allen vier Evangelien – 18 Tage.',
    'en': 'The suffering, death and resurrection of Jesus in all four Gospels – 18 days.',
    'ru': 'Страдания, смерть и воскресение Иисуса во всех четырёх Евангелиях – 18 дней.',
    'es': 'Pasión, muerte y resurrección de Jesús en los cuatro Evangelios: 18 días.',
    'pl': 'Męka, śmierć i zmartwychwstanie Jezusa we wszystkich czterech Ewangeliach – 18 dni.',
    'tr': 'İsa’nın çilesi, ölümü ve dirilişi dört İncil’de – 18 gün.',
    'he': 'סבלו, מותו ותחייתו של ישוע בכל ארבע הבשורות – 18 ימים.',
  },
};
