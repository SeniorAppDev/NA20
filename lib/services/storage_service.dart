import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StorageService extends ChangeNotifier {
  static StorageService? _instance;
  static StorageService get instance => _instance ??= StorageService._();

  late SharedPreferences _prefs;

  // Storage keys
  static const String _keyFollowedTeams = 'followed_teams';
  static const String _keyFollowedPlayers = 'followed_players';
  static const String _keyFollowedLeagues = 'followed_leagues';
  static const String _keyOnboardingComplete = 'onboarding_complete';
  static const String _keySelectedTheme = 'selected_theme';
  static const String _keyNotificationTeams = 'notification_teams';
  static const String _keyNotificationMatches = 'notification_matches';
  static const String _keyNotificationLeagues = 'notification_leagues';
  static const String _keyNotificationPlayers = 'notification_players';
  static const String _keyNotificationsEnabled = 'notifications_enabled';
  static const String _keyNotifyKickOff = 'notify_kick_off';
  static const String _keyNotifyMatchReminder = 'notify_match_reminder';
  static const String _keyNotifyGoals = 'notify_goals';
  static const String _keyNotifyRedCards = 'notify_red_cards';
  static const String _keyNotifyHalfTime = 'notify_half_time';
  static const String _keyNotifyFullTime = 'notify_full_time';
  static const String _keyNotificationPermissionRequested = 'notification_permission_requested';
  static const String _keyDelayNotifications = 'delay_notifications';
  static const String _keyLiveActivitiesEnabled = 'live_activities_enabled';
  static const String _keySelectedLanguage = 'selected_language';

  // Stored values
  bool isOnboardingComplete = false;
  List<Map<String, String>> followedTeams = [];
  List<Map<String, String>> followedPlayers = [];
  List<String> followedLeagues = [];
  List<String> notificationTeams = [];
  List<String> notificationMatches = [];
  List<String> notificationLeagues = [];
  List<String> notificationPlayers = [];
  String selectedTheme = 'navy';
  bool notificationsEnabled = true;
  bool notifyKickOff = true;
  bool notifyMatchReminder = true;
  bool notifyGoals = true;
  bool notifyRedCards = true;
  bool notifyHalfTime = true;
  bool notifyFullTime = true;
  bool notificationPermissionRequested = false;
  bool delayNotifications = false;
  bool liveActivitiesEnabled = true;
  String selectedLanguage = 'EN';

  StorageService._();

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _loadAll();
  }

  void _loadAll() {
    isOnboardingComplete = _prefs.getBool(_keyOnboardingComplete) ?? false;
    selectedTheme = _prefs.getString(_keySelectedTheme) ?? 'navy';

    final storedLang = _prefs.getString(_keySelectedLanguage) ?? 'EN';
    selectedLanguage = ['EN', 'DE', 'IT', 'ES'].contains(storedLang) ? storedLang : 'EN';

    // Load followed teams
    final teamsJson = _prefs.getStringList(_keyFollowedTeams) ?? [];
    followedTeams = teamsJson
        .map((e) => Map<String, String>.from(jsonDecode(e)))
        .toList();

    // Load followed players
    final playersJson = _prefs.getStringList(_keyFollowedPlayers) ?? [];
    followedPlayers = playersJson
        .map((e) => Map<String, String>.from(jsonDecode(e)))
        .toList();

    // Load followed leagues
    followedLeagues = _prefs.getStringList(_keyFollowedLeagues) ?? [];

    // Load notification preferences
    notificationTeams = _prefs.getStringList(_keyNotificationTeams) ?? [];
    notificationMatches = _prefs.getStringList(_keyNotificationMatches) ?? [];
    notificationLeagues = _prefs.getStringList(_keyNotificationLeagues) ?? [];
    notificationPlayers = _prefs.getStringList(_keyNotificationPlayers) ?? [];

    notificationsEnabled = _prefs.getBool(_keyNotificationsEnabled) ?? true;
    notifyKickOff = _prefs.getBool(_keyNotifyKickOff) ?? true;
    notifyMatchReminder = _prefs.getBool(_keyNotifyMatchReminder) ?? true;
    notifyGoals = _prefs.getBool(_keyNotifyGoals) ?? true;
    notifyRedCards = _prefs.getBool(_keyNotifyRedCards) ?? true;
    notifyHalfTime = _prefs.getBool(_keyNotifyHalfTime) ?? true;
    notifyFullTime = _prefs.getBool(_keyNotifyFullTime) ?? true;
    notificationPermissionRequested = _prefs.getBool(_keyNotificationPermissionRequested) ?? false;
    delayNotifications = _prefs.getBool(_keyDelayNotifications) ?? false;
    liveActivitiesEnabled = _prefs.getBool(_keyLiveActivitiesEnabled) ?? true;
  }

  // MARK: - Onboarding

  Future<void> completeOnboarding() async {
    isOnboardingComplete = true;
    await _prefs.setBool(_keyOnboardingComplete, true);
    notifyListeners();
  }

  // MARK: - Theme

  Future<void> setTheme(String theme) async {
    selectedTheme = theme;
    await _prefs.setString(_keySelectedTheme, theme);
    notifyListeners();
  }

  // MARK: - Language

  Future<void> setLanguage(String code) async {
    if (selectedLanguage == code) return;
    selectedLanguage = code;
    await _prefs.setString(_keySelectedLanguage, code);
    notifyListeners();
  }

  // MARK: - Teams

  Future<void> addTeam(Map<String, String> team) async {
    if (followedTeams.any((t) => t['id'] == team['id'])) return;
    followedTeams.add(team);
    await _saveTeams();
    // Auto-enable notifications when following a team
    final teamId = team['id'];
    if (teamId != null) {
      await enableTeamNotification(teamId);
    }
    notifyListeners();
  }

  Future<void> removeTeam(String teamId) async {
    followedTeams.removeWhere((t) => t['id'] == teamId);
    await _saveTeams();
    // Auto-disable notifications when unfollowing a team
    await disableTeamNotification(teamId);
    notifyListeners();
  }

  bool isTeamFollowed(String teamId) {
    return followedTeams.any((t) => t['id'] == teamId);
  }

  Future<void> _saveTeams() async {
    final teamsJson = followedTeams.map((e) => jsonEncode(e)).toList();
    await _prefs.setStringList(_keyFollowedTeams, teamsJson);
  }

  // MARK: - Players

  Future<void> addPlayer(Map<String, String> player) async {
    if (followedPlayers.any((p) => p['id'] == player['id'])) return;
    followedPlayers.add(player);
    await _savePlayers();
    // Auto-enable notifications when following a player
    final playerId = player['id'];
    if (playerId != null) {
      await enablePlayerNotification(playerId);
    }
    notifyListeners();
  }

  Future<void> removePlayer(String playerId) async {
    followedPlayers.removeWhere((p) => p['id'] == playerId);
    await _savePlayers();
    // Auto-disable notifications when unfollowing a player
    await disablePlayerNotification(playerId);
    notifyListeners();
  }

  bool isPlayerFollowed(String playerId) {
    return followedPlayers.any((p) => p['id'] == playerId);
  }

  Future<void> _savePlayers() async {
    final playersJson = followedPlayers.map((e) => jsonEncode(e)).toList();
    await _prefs.setStringList(_keyFollowedPlayers, playersJson);
  }

  // MARK: - Leagues

  Future<void> followLeague(String leagueKey) async {
    if (followedLeagues.contains(leagueKey)) return;
    followedLeagues.add(leagueKey);
    await _prefs.setStringList(_keyFollowedLeagues, followedLeagues);
    // Auto-enable notifications
    await enableLeagueNotification(leagueKey);
    notifyListeners();
  }

  Future<void> unfollowLeague(String leagueKey) async {
    followedLeagues.remove(leagueKey);
    await _prefs.setStringList(_keyFollowedLeagues, followedLeagues);
    await disableLeagueNotification(leagueKey);
    notifyListeners();
  }

  bool isLeagueFollowed(String leagueKey) {
    return followedLeagues.contains(leagueKey);
  }

  // MARK: - Team Notifications

  bool isTeamNotificationEnabled(String teamId) {
    return notificationTeams.contains(teamId);
  }

  Future<void> enableTeamNotification(String teamId) async {
    if (notificationTeams.contains(teamId)) return;
    notificationTeams.add(teamId);
    await _prefs.setStringList(_keyNotificationTeams, notificationTeams);
    notifyListeners();
  }

  Future<void> disableTeamNotification(String teamId) async {
    notificationTeams.remove(teamId);
    await _prefs.setStringList(_keyNotificationTeams, notificationTeams);
    notifyListeners();
  }

  // MARK: - Match Notifications

  bool isMatchNotificationEnabled(String matchId) {
    return notificationMatches.contains(matchId);
  }

  Future<void> enableMatchNotification(String matchId) async {
    if (notificationMatches.contains(matchId)) return;
    notificationMatches.add(matchId);
    await _prefs.setStringList(_keyNotificationMatches, notificationMatches);
    notifyListeners();
  }

  Future<void> disableMatchNotification(String matchId) async {
    notificationMatches.remove(matchId);
    await _prefs.setStringList(_keyNotificationMatches, notificationMatches);
    notifyListeners();
  }

  // MARK: - League Notifications

  bool isLeagueNotificationEnabled(String leagueKey) {
    return notificationLeagues.contains(leagueKey);
  }

  Future<void> enableLeagueNotification(String leagueKey) async {
    if (notificationLeagues.contains(leagueKey)) return;
    notificationLeagues.add(leagueKey);
    await _prefs.setStringList(_keyNotificationLeagues, notificationLeagues);
    notifyListeners();
  }

  Future<void> disableLeagueNotification(String leagueKey) async {
    notificationLeagues.remove(leagueKey);
    await _prefs.setStringList(_keyNotificationLeagues, notificationLeagues);
    notifyListeners();
  }

  // MARK: - Player Notifications

  bool isPlayerNotificationEnabled(String playerId) {
    return notificationPlayers.contains(playerId);
  }

  Future<void> enablePlayerNotification(String playerId) async {
    if (notificationPlayers.contains(playerId)) return;
    notificationPlayers.add(playerId);
    await _prefs.setStringList(_keyNotificationPlayers, notificationPlayers);
    notifyListeners();
  }

  Future<void> disablePlayerNotification(String playerId) async {
    notificationPlayers.remove(playerId);
    await _prefs.setStringList(_keyNotificationPlayers, notificationPlayers);
    notifyListeners();
  }

  // MARK: - Notification Preferences

  Future<void> setNotificationsEnabled(bool enabled) async {
    notificationsEnabled = enabled;
    await _prefs.setBool(_keyNotificationsEnabled, enabled);
    notifyListeners();
  }

  Future<void> setNotifyKickOff(bool enabled) async {
    notifyKickOff = enabled;
    await _prefs.setBool(_keyNotifyKickOff, enabled);
    notifyListeners();
  }

  Future<void> setNotifyMatchReminder(bool enabled) async {
    notifyMatchReminder = enabled;
    await _prefs.setBool(_keyNotifyMatchReminder, enabled);
    notifyListeners();
  }

  Future<void> setNotifyGoals(bool enabled) async {
    notifyGoals = enabled;
    await _prefs.setBool(_keyNotifyGoals, enabled);
    notifyListeners();
  }

  Future<void> setNotifyRedCards(bool enabled) async {
    notifyRedCards = enabled;
    await _prefs.setBool(_keyNotifyRedCards, enabled);
    notifyListeners();
  }

  Future<void> setNotifyHalfTime(bool enabled) async {
    notifyHalfTime = enabled;
    await _prefs.setBool(_keyNotifyHalfTime, enabled);
    notifyListeners();
  }

  Future<void> setNotifyFullTime(bool enabled) async {
    notifyFullTime = enabled;
    await _prefs.setBool(_keyNotifyFullTime, enabled);
    notifyListeners();
  }

  Future<void> setDelayNotifications(bool enabled) async {
    delayNotifications = enabled;
    await _prefs.setBool(_keyDelayNotifications, enabled);
    notifyListeners();
  }

  Future<void> setLiveActivitiesEnabled(bool enabled) async {
    liveActivitiesEnabled = enabled;
    await _prefs.setBool(_keyLiveActivitiesEnabled, enabled);
    notifyListeners();
  }

  // MARK: - Notification Permission

  Future<void> markNotificationPermissionRequested() async {
    notificationPermissionRequested = true;
    await _prefs.setBool(_keyNotificationPermissionRequested, true);
    notifyListeners();
  }

  // MARK: - Reset

  Future<void> resetAll() async {
    followedTeams = [];
    followedPlayers = [];
    followedLeagues = [];
    notificationTeams = [];
    notificationMatches = [];
    notificationLeagues = [];
    notificationPlayers = [];
    isOnboardingComplete = false;
    selectedTheme = 'navy';
    notificationsEnabled = true;
    notifyKickOff = true;
    notifyMatchReminder = true;
    notifyGoals = true;
    notifyRedCards = true;
    notifyHalfTime = true;
    notifyFullTime = true;
    notificationPermissionRequested = false;
    delayNotifications = false;
    liveActivitiesEnabled = true;

    await _prefs.clear();
    notifyListeners();
  }
}
