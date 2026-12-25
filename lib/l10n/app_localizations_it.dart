// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get tagline => 'TOCCA A RITMO';

  @override
  String get addSong => 'AGGIUNGI CANZONE';

  @override
  String get songName => 'Nome canzone';

  @override
  String get songNameHint => 'Inserisci il titolo';

  @override
  String get chooseAudio => 'Scegli audio';

  @override
  String get cancel => 'ANNULLA';

  @override
  String get add => 'AGGIUNGI';

  @override
  String get addYourSong => 'Aggiungi la tua canzone';

  @override
  String get howToPlay => 'Come si gioca';

  @override
  String get noSongsYet => 'NESSUNA CANZONE';

  @override
  String get noSongsHint =>
      'Aggiungi i tuoi file audio qui sotto per iniziare a giocare!';

  @override
  String bestScoreShort(int score) {
    return 'RECORD: $score';
  }

  @override
  String get customArtist => 'Personalizzata';

  @override
  String get settingsTitle => 'IMPOSTAZIONI';

  @override
  String get hapticsSection => 'VIBRAZIONE';

  @override
  String get hapticFeedback => 'Feedback tattile';

  @override
  String get gameplaySection => 'GAMEPLAY';

  @override
  String get allowMistakes => 'Consenti errori';

  @override
  String get speedSection => 'VELOCITÀ';

  @override
  String get speedNormal => 'Normale';

  @override
  String get speedFast => 'Veloce';

  @override
  String get themeSection => 'TEMA';

  @override
  String get languageSection => 'LINGUA';

  @override
  String get systemDefault => 'Lingua di sistema';

  @override
  String get langEnglish => 'English';

  @override
  String get langItalian => 'Italiano';

  @override
  String get resetHighScores => 'AZZERA RECORD';

  @override
  String get resetScoresTitle => 'Azzerare i record?';

  @override
  String get resetScoresMessage =>
      'Vuoi davvero azzerare tutti i record e le stelle salvate?';

  @override
  String get reset => 'AZZERA';

  @override
  String get themeNameClean => 'Studio Chiaro';

  @override
  String get themeNameAmoled => 'AMOLED Prism';

  @override
  String get themeNameCyberpunk => 'Neon Cyber';

  @override
  String get themeNameSynthwave => 'Synthwave';

  @override
  String get themeNameRetroArcade => '8-Bit Arcade';

  @override
  String get themeNameAurora => 'Aurora';

  @override
  String get themeNameCrimson => 'Magma Pulse';

  @override
  String get themeNameSakura => 'Sakura Bloom';

  @override
  String get paused => 'PAUSA';

  @override
  String get resume => 'RIPRENDI';

  @override
  String get home => 'HOME';

  @override
  String get songCompleted => 'CANZONE COMPLETATA!';

  @override
  String get outOfRhythm => 'FUORI RITMO!';

  @override
  String get score => 'Punteggio';

  @override
  String get bestScore => 'Record';

  @override
  String get playAgain => 'RIGIOCA';

  @override
  String get tryAgain => 'RIPROVA';

  @override
  String get start => 'START';

  @override
  String get qualityPerfect => 'PERFETTO!';

  @override
  String get qualityGreat => 'OTTIMO!';

  @override
  String get qualityGood => 'BUONO';

  @override
  String get qualityMiss => 'MANCATO!';

  @override
  String comboLabel(int combo) {
    return '${combo}x COMBO';
  }

  @override
  String get howToPlayTitle => 'COME SI GIOCA';

  @override
  String get singleTapTitle => 'TILES A TOCCO SINGOLO';

  @override
  String get singleTapSubtitle =>
      'Tocca ogni tile proprio quando raggiunge la linea in basso.';

  @override
  String get singleTapPoint1 =>
      'Tocca quando il tile raggiunge la linea di giudizio bianca.';

  @override
  String get singleTapPoint2 =>
      'Toccare più vicino al centro assegna la valutazione PERFETTO!.';

  @override
  String get singleTapPoint3 => 'Un singolo tocco rimuove subito il tile.';

  @override
  String get holdTilesTitle => 'TIENI PREMUTO I TILES';

  @override
  String get holdTilesSubtitle =>
      'Riconoscibili dalla testa circolare e dalla linea retta.';

  @override
  String get holdTilesPoint1 =>
      'Tocca la testa circolare quando raggiunge la linea, poi tieni premuto.';

  @override
  String get holdTilesPoint2 =>
      'Mantenere premuto carica punti bonus e aumenta il tuo combo.';

  @override
  String get holdTilesPoint3 =>
      'Rilasciare in anticipo non causa game over: qualsiasi tocco o pressione prolungata è valida!';

  @override
  String get avoidMistakesTitle => 'EVITA GLI ERRORI';

  @override
  String get avoidMistakesSubtitle => 'Non interrompere la tua canzone.';

  @override
  String get avoidMistakesPoint1 =>
      'Non toccare mai una corsia vuota in cui non sta passando nessun tile.';

  @override
  String get avoidMistakesPoint2 =>
      'Non lasciare che i tile superino il fondo dello schermo senza toccarli.';

  @override
  String get avoidMistakesPoint3 =>
      'Usa più dita per le canzoni con BPM veloci.';

  @override
  String get judgmentLine => 'LINEA DI GIUDIZIO';

  @override
  String get tap => 'TOCCA';

  @override
  String get chargingCombo => 'COMBO IN CARICA';

  @override
  String get missTriggerTitle => 'ERRORE FATALE';

  @override
  String get missTriggerText =>
      'Toccare spazi vuoti o lasciare cadere i tile senza toccarli termina subito la partita.';

  @override
  String get gotItLetsPlay => 'CHIARO, GIOCHIAMO!';

  @override
  String get onlineSearch => 'Cerca brani online';

  @override
  String get searchSongsTitle => 'SCOPRI';

  @override
  String get searchHint => 'Cerca un brano o un artista...';

  @override
  String get searchPromptHint =>
      'Cerca un brano o un artista, o tocca un genere qui sopra.';

  @override
  String get recentlyPlayed => 'RIPRODOTTI DI RECENTE';

  @override
  String get cachedBadge => 'IN CACHE';

  @override
  String get offlineBadge => 'OFFLINE';

  @override
  String get clearRecent => 'Svuota';

  @override
  String get loadMore => 'Carica altri';

  @override
  String get searchErrorTitle => 'IMPOSSIBILE CARICARE';

  @override
  String get searchEmptyTitle => 'NESSUN RISULTATO';

  @override
  String get searchEmptyHint => 'Prova con un altro titolo o artista.';

  @override
  String get retry => 'RIPROVA';

  @override
  String get saveToLibrary => 'Salva nella libreria';

  @override
  String get savedToLibrary => 'Salvato nella libreria';

  @override
  String get removedFromLibrary => 'Rimosso dalla libreria';

  @override
  String get liveNotSupported =>
      'I live stream non sono supportati in Echo Tiles.';

  @override
  String get liveBadge => 'LIVE';

  @override
  String get loadingAudio => 'CARICAMENTO AUDIO...';

  @override
  String get streamErrorTitle => 'AUDIO NON DISPONIBILE';

  @override
  String get streamErrorHint =>
      'Impossibile riprodurre questo brano. Controlla la connessione e riprova.';

  @override
  String get beatSyncedBadge => 'A RITMO';

  @override
  String get accuracy => 'Precisione';

  @override
  String speedUpNotice(int prev, int next) {
    return 'VELOCITÀ: ${prev}x → ${next}x';
  }

  @override
  String get resetSpeedTo1x => 'Reimposta velocità a 1x';

  @override
  String get difficultyLabel => 'Difficoltà';

  @override
  String get downloadSong => 'Scarica offline';

  @override
  String get downloaded => 'Scaricato offline';

  @override
  String get downloadFailed => 'Download fallito';

  @override
  String get syncSection => 'SINCRONIA AUDIO';

  @override
  String get audioOffsetLabel => 'Offset Tocco / Audio';

  @override
  String get audioOffsetHint =>
      'Aumenta se l\'audio arriva in ritardo (es. Bluetooth).';

  @override
  String get preparingAudio => 'PREPARAZIONE AUDIO...';

  @override
  String get fetchingSong => 'CARICAMENTO BRANO PER IL RITMO...';

  @override
  String get loadingCachedBeats => 'CARICAMENTO MAPPA RITMO...';

  @override
  String get analyzingBeats => 'ANALISI RITMO E STRUMENTI...';

  @override
  String newModeRecord(String mode) {
    return 'NUOVO RECORD $mode!';
  }

  @override
  String autoSyncLabel(String delta) {
    return 'Auto-sincronia ${delta}ms';
  }

  @override
  String get hintEarly => 'PRESTO';

  @override
  String get hintLate => 'TARDI';

  @override
  String dropsCount(int count) {
    return '$count DROP';
  }

  @override
  String notesCountLabel(int count) {
    return '$count NOTE';
  }

  @override
  String speedBadgeLabel(int speed) {
    return 'VELOCITÀ ${speed}x';
  }

  @override
  String get overdriveLabel => 'OVERDRIVE 2x';

  @override
  String get runInBackground => 'ESEGUI IN BACKGROUND';

  @override
  String get bgReadyToPlay => 'Pronta! Tocca per giocare.';

  @override
  String get queuedInBackground => 'Preparazione in background...';

  @override
  String get tapToCalibrate => 'TOCCA PER CALIBRARE';

  @override
  String get calibrationTitle => 'SINCRONIA AUDIO';

  @override
  String get calibrationHint =>
      'Tocca il pad quando l\'anello raggiunge il centro (120 BPM).';

  @override
  String calibrationSaved(String offset) {
    return 'Offset stimato: ${offset}ms';
  }

  @override
  String calibrationProgress(int current, int total) {
    return 'Tocca a ritmo: $current/$total';
  }

  @override
  String get bluetoothWarning =>
      'Gli auricolari Bluetooth aggiungono spesso 150–300ms di ritardo. Usa altoparlanti/cavo o calibra.';

  @override
  String get calibrationTapPad => 'TOCCA A RITMO';

  @override
  String get calibrationSaveOffset => 'SALVA OFFSET';

  @override
  String get calibrationRetry => 'RICALIBRA';

  @override
  String get diagnosticsSection => 'DIAGNOSTICA';

  @override
  String get usageLogToggle => 'Log utilizzo locale';

  @override
  String usageLogHint(int events, String kb) {
    return 'Salvato solo sul dispositivo (echotiles_usage.jsonl) — $events eventi ($kb KB).';
  }

  @override
  String get clearUsageLog => 'Svuota log utilizzo locale';

  @override
  String modeBestBanner(String mode) {
    return 'RECORD • $mode';
  }

  @override
  String get noRecordYet => 'Nessun punteggio';
}
