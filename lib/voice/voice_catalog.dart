import 'package:shared_preferences/shared_preferences.dart';

enum VoiceGender { male, female }

class VoiceOption {
  const VoiceOption({
    required this.id,
    required this.name,
    required this.englishName,
    required this.gender,
    required this.language,
    required this.description,
    required this.fallbackPitch,
    required this.fallbackRate,
  });

  final String id;
  final String name;
  final String englishName;
  final VoiceGender gender;
  final String language;
  final String description;
  final double fallbackPitch;
  final double fallbackRate;

  String localizedName(bool isEnglish) => isEnglish ? englishName : name;

  String localizedDescription(bool isEnglish) {
    if (!isEnglish) return description;
    return switch (id) {
      'fahad' => 'Warm, clear Modern Standard Arabic male voice',
      'sultan' => 'Steady, confident Arabic male voice',
      'abdullah' => 'Calm, thoughtful Arabic male voice',
      'lulwa' => 'Friendly, lively Arabic female voice',
      'noura' => 'Refined, balanced Arabic female voice',
      'aisha' => 'Warm, expressive Arabic female voice',
      'troy' => 'Deep English male voice',
      'daniel' => 'Balanced English male voice',
      'austin' => 'Energetic English male voice',
      'autumn' => 'Warm English female voice',
      'diana' => 'Clear English female voice',
      'hannah' => 'Soft English female voice',
      _ => description,
    };
  }
}

const VoiceOption defaultVoiceOption = VoiceOption(
  id: 'fahad',
  name: 'فهد',
  englishName: 'Fahad',
  gender: VoiceGender.male,
  language: 'ar',
  description: 'صوت عربي رجالي دافئ وواضح للفصحى',
  fallbackPitch: 0.96,
  fallbackRate: 1.0,
);

const List<VoiceOption> builtInVoices = [
  defaultVoiceOption,
  VoiceOption(
    id: 'sultan',
    name: 'سلطان',
    englishName: 'Sultan',
    gender: VoiceGender.male,
    language: 'ar',
    description: 'صوت رجالي رزين ومباشر',
    fallbackPitch: 0.88,
    fallbackRate: 1.02,
  ),
  VoiceOption(
    id: 'abdullah',
    name: 'عبدالله',
    englishName: 'Abdullah',
    gender: VoiceGender.male,
    language: 'ar',
    description: 'صوت رجالي هادئ وحكيم',
    fallbackPitch: 0.82,
    fallbackRate: 0.92,
  ),
  VoiceOption(
    id: 'lulwa',
    name: 'لولوة',
    englishName: 'Lulwa',
    gender: VoiceGender.female,
    language: 'ar',
    description: 'صوت نسائي لطيف وحيوي',
    fallbackPitch: 1.18,
    fallbackRate: 1.04,
  ),
  VoiceOption(
    id: 'noura',
    name: 'نورة',
    englishName: 'Noura',
    gender: VoiceGender.female,
    language: 'ar',
    description: 'صوت نسائي راقي وموزون',
    fallbackPitch: 1.10,
    fallbackRate: 0.98,
  ),
  VoiceOption(
    id: 'aisha',
    name: 'عائشة',
    englishName: 'Aisha',
    gender: VoiceGender.female,
    language: 'ar',
    description: 'صوت نسائي دافئ ومعبّر',
    fallbackPitch: 1.14,
    fallbackRate: 1.0,
  ),
  VoiceOption(
    id: 'troy',
    name: 'تروي',
    englishName: 'Troy',
    gender: VoiceGender.male,
    language: 'en',
    description: 'صوت إنجليزي رجالي عميق',
    fallbackPitch: 0.84,
    fallbackRate: 0.96,
  ),
  VoiceOption(
    id: 'daniel',
    name: 'دانيال',
    englishName: 'Daniel',
    gender: VoiceGender.male,
    language: 'en',
    description: 'صوت إنجليزي رجالي متزن',
    fallbackPitch: 0.92,
    fallbackRate: 1.0,
  ),
  VoiceOption(
    id: 'austin',
    name: 'أوستن',
    englishName: 'Austin',
    gender: VoiceGender.male,
    language: 'en',
    description: 'صوت إنجليزي رجالي نشيط',
    fallbackPitch: 1.0,
    fallbackRate: 1.06,
  ),
  VoiceOption(
    id: 'autumn',
    name: 'أوتوم',
    englishName: 'Autumn',
    gender: VoiceGender.female,
    language: 'en',
    description: 'صوت إنجليزي نسائي دافئ',
    fallbackPitch: 1.12,
    fallbackRate: 1.0,
  ),
  VoiceOption(
    id: 'diana',
    name: 'ديانا',
    englishName: 'Diana',
    gender: VoiceGender.female,
    language: 'en',
    description: 'صوت إنجليزي نسائي واضح',
    fallbackPitch: 1.16,
    fallbackRate: 0.98,
  ),
  VoiceOption(
    id: 'hannah',
    name: 'هانا',
    englishName: 'Hannah',
    gender: VoiceGender.female,
    language: 'en',
    description: 'صوت إنجليزي نسائي ناعم',
    fallbackPitch: 1.22,
    fallbackRate: 0.95,
  ),
];

VoiceOption findVoiceById(String? id) {
  if (id == null || id.isEmpty) return defaultVoiceOption;
  for (final voice in builtInVoices) {
    if (voice.id == id) return voice;
  }
  return defaultVoiceOption;
}

class VoicePreferencesState {
  const VoicePreferencesState({
    required this.voiceId,
    required this.autoSpeak,
    required this.playbackRate,
  });

  final String voiceId;
  final bool autoSpeak;
  final double playbackRate;
}

class VoicePreferencesStore {
  static const _voiceIdKey = 'tobi.selected-voice-id';
  static const _autoSpeakKey = 'tobi.auto-speak';
  static const _playbackRateKey = 'tobi.speech-rate';

  Future<VoicePreferencesState> load() async {
    final prefs = await SharedPreferences.getInstance();
    return VoicePreferencesState(
      voiceId: prefs.getString(_voiceIdKey) ?? defaultVoiceOption.id,
      autoSpeak: prefs.getBool(_autoSpeakKey) ?? false,
      playbackRate: prefs.getDouble(_playbackRateKey) ?? 1.0,
    );
  }

  Future<void> saveVoiceId(String voiceId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_voiceIdKey, voiceId);
  }

  Future<void> saveAutoSpeak(bool autoSpeak) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoSpeakKey, autoSpeak);
  }

  Future<void> savePlaybackRate(double rate) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_playbackRateKey, rate);
  }
}
