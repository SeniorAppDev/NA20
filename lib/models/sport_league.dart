class SportLeague {
  final String id;
  final String sport;
  final String league;
  final String displayName;
  final String shortName;
  final String flagEmoji;

  const SportLeague({
    required this.id,
    required this.sport,
    required this.league,
    required this.displayName,
    required this.shortName,
    required this.flagEmoji,
  });

  static const String baseURL = 'https://site.api.espn.com/apis/site/v2/sports';
  static const String standingsBase = 'https://site.api.espn.com/apis/v2/sports';

  String get scoreboardURL => '$baseURL/$sport/$league/scoreboard';

  String teamDetailURL(String teamId) => '$baseURL/$sport/$league/teams/$teamId';

  String get standingsURL => '$standingsBase/$sport/$league/standings';

  String get newsURL => '$baseURL/$sport/$league/news';

  String get teamsURL => '$baseURL/$sport/$league/teams';

  String scoreboardURLForDate(String date) => '$baseURL/$sport/$league/scoreboard?dates=$date';

  String get country {
    switch (league) {
      case 'eng.1':
      case 'eng.2':
      case 'eng.3':
      case 'eng.4':
      case 'eng.fa':
      case 'eng.league_cup':
        return 'England';
      case 'esp.1':
      case 'esp.2':
      case 'esp.copa_del_rey':
        return 'Spain';
      case 'ger.1':
      case 'ger.2':
      case 'ger.dfb_pokal':
        return 'Germany';
      case 'ita.1':
      case 'ita.2':
      case 'ita.coppa_italia':
        return 'Italy';
      case 'fra.1':
      case 'fra.2':
      case 'fra.coupe_de_france':
        return 'France';
      case 'por.1':
        return 'Portugal';
      case 'ned.1':
        return 'Netherlands';
      case 'bel.1':
        return 'Belgium';
      case 'sco.1':
        return 'Scotland';
      case 'tur.1':
        return 'Turkey';
      case 'gre.1':
        return 'Greece';
      case 'aut.1':
        return 'Austria';
      case 'sui.1':
        return 'Switzerland';
      case 'rus.1':
        return 'Russia';
      case 'nor.1':
        return 'Norway';
      case 'swe.1':
        return 'Sweden';
      case 'den.1':
        return 'Denmark';
      case 'cze.1':
        return 'Czechia';
      case 'usa.1':
      case 'usa.nwsl':
      case 'usa.usl.1':
      case 'usa.open':
        return 'USA';
      case 'mex.1':
      case 'mex.2':
        return 'Mexico';
      case 'bra.1':
        return 'Brazil';
      case 'arg.1':
        return 'Argentina';
      case 'col.1':
        return 'Colombia';
      case 'chi.1':
        return 'Chile';
      case 'sau.1':
        return 'Saudi Arabia';
      case 'aus.1':
        return 'Australia';
      case 'jpn.1':
        return 'Japan';
      case 'chn.1':
        return 'China';
      case 'ind.1':
        return 'India';
      case 'uefa.champions':
      case 'uefa.europa':
      case 'uefa.nations':
      case 'uefa.euro':
        return 'Europe';
      case 'conmebol.libertadores':
      case 'conmebol.sudamericana':
        return 'South America';
      case 'concacaf.champions':
      case 'concacaf.gold':
        return 'North America';
      case 'fifa.world':
      case 'fifa.cwc':
      case 'fifa.friendly':
        return 'World';
      default:
        return '';
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SportLeague && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

class SupportedLeagues {
  // MARK: - Top 5 European Leagues
  static const epl = SportLeague(
    id: 'epl', sport: 'soccer', league: 'eng.1',
    displayName: 'Premier League', shortName: 'EPL', flagEmoji: '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
  );
  static const laLiga = SportLeague(
    id: 'laliga', sport: 'soccer', league: 'esp.1',
    displayName: 'La Liga', shortName: 'La Liga', flagEmoji: '🇪🇸',
  );
  static const serieA = SportLeague(
    id: 'seriea', sport: 'soccer', league: 'ita.1',
    displayName: 'Serie A', shortName: 'Serie A', flagEmoji: '🇮🇹',
  );
  static const bundesliga = SportLeague(
    id: 'bundesliga', sport: 'soccer', league: 'ger.1',
    displayName: 'Bundesliga', shortName: 'Bundesliga', flagEmoji: '🇩🇪',
  );
  static const ligue1 = SportLeague(
    id: 'ligue1', sport: 'soccer', league: 'fra.1',
    displayName: 'Ligue 1', shortName: 'Ligue 1', flagEmoji: '🇫🇷',
  );

  // MARK: - Second Divisions (Europe)
  static const championship = SportLeague(
    id: 'championship', sport: 'soccer', league: 'eng.2',
    displayName: 'EFL Championship', shortName: 'Champ', flagEmoji: '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
  );
  static const leagueOne = SportLeague(
    id: 'league1', sport: 'soccer', league: 'eng.3',
    displayName: 'EFL League One', shortName: 'L1', flagEmoji: '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
  );
  static const leagueTwo = SportLeague(
    id: 'league2', sport: 'soccer', league: 'eng.4',
    displayName: 'EFL League Two', shortName: 'L2', flagEmoji: '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
  );
  static const laLiga2 = SportLeague(
    id: 'laliga2', sport: 'soccer', league: 'esp.2',
    displayName: 'La Liga 2', shortName: 'La Liga 2', flagEmoji: '🇪🇸',
  );
  static const bundesliga2 = SportLeague(
    id: 'bundesliga2', sport: 'soccer', league: 'ger.2',
    displayName: '2. Bundesliga', shortName: '2. BL', flagEmoji: '🇩🇪',
  );
  static const serieB = SportLeague(
    id: 'serieb', sport: 'soccer', league: 'ita.2',
    displayName: 'Serie B', shortName: 'Serie B', flagEmoji: '🇮🇹',
  );
  static const ligue2 = SportLeague(
    id: 'ligue2', sport: 'soccer', league: 'fra.2',
    displayName: 'Ligue 2', shortName: 'Ligue 2', flagEmoji: '🇫🇷',
  );

  // MARK: - Domestic Cups
  static const faCup = SportLeague(
    id: 'facup', sport: 'soccer', league: 'eng.fa',
    displayName: 'FA Cup', shortName: 'FA Cup', flagEmoji: '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
  );
  static const carabaoCup = SportLeague(
    id: 'carabao', sport: 'soccer', league: 'eng.league_cup',
    displayName: 'Carabao Cup', shortName: 'EFL Cup', flagEmoji: '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
  );
  static const copaDelRey = SportLeague(
    id: 'copadelrey', sport: 'soccer', league: 'esp.copa_del_rey',
    displayName: 'Copa del Rey', shortName: 'Copa', flagEmoji: '🇪🇸',
  );
  static const dfbPokal = SportLeague(
    id: 'dfbpokal', sport: 'soccer', league: 'ger.dfb_pokal',
    displayName: 'DFB-Pokal', shortName: 'DFB', flagEmoji: '🇩🇪',
  );
  static const coppaItalia = SportLeague(
    id: 'coppaitalia', sport: 'soccer', league: 'ita.coppa_italia',
    displayName: 'Coppa Italia', shortName: 'Coppa', flagEmoji: '🇮🇹',
  );
  static const coupeDeFrance = SportLeague(
    id: 'coupedefrance', sport: 'soccer', league: 'fra.coupe_de_france',
    displayName: 'Coupe de France', shortName: 'CdF', flagEmoji: '🇫🇷',
  );
  static const usOpenCup = SportLeague(
    id: 'usopen', sport: 'soccer', league: 'usa.open',
    displayName: 'U.S. Open Cup', shortName: 'Open Cup', flagEmoji: '🇺🇸',
  );

  // MARK: - UEFA Competitions
  static const championsLeague = SportLeague(
    id: 'ucl', sport: 'soccer', league: 'uefa.champions',
    displayName: 'Champions League', shortName: 'UCL', flagEmoji: '🇪🇺',
  );
  static const europaLeague = SportLeague(
    id: 'uel', sport: 'soccer', league: 'uefa.europa',
    displayName: 'Europa League', shortName: 'UEL', flagEmoji: '🇪🇺',
  );
  static const nationsLeague = SportLeague(
    id: 'unl', sport: 'soccer', league: 'uefa.nations',
    displayName: 'Nations League', shortName: 'UNL', flagEmoji: '🇪🇺',
  );
  static const euro = SportLeague(
    id: 'euro', sport: 'soccer', league: 'uefa.euro',
    displayName: 'UEFA Euro', shortName: 'Euro', flagEmoji: '🇪🇺',
  );

  // MARK: - Other European Leagues
  static const primeiraLiga = SportLeague(
    id: 'primeiraliga', sport: 'soccer', league: 'por.1',
    displayName: 'Primeira Liga', shortName: 'Liga PT', flagEmoji: '🇵🇹',
  );
  static const eredivisie = SportLeague(
    id: 'eredivisie', sport: 'soccer', league: 'ned.1',
    displayName: 'Eredivisie', shortName: 'Ere', flagEmoji: '🇳🇱',
  );
  static const belgianPro = SportLeague(
    id: 'belgianpro', sport: 'soccer', league: 'bel.1',
    displayName: 'Belgian Pro League', shortName: 'JPL', flagEmoji: '🇧🇪',
  );
  static const scottishPrem = SportLeague(
    id: 'scottishprem', sport: 'soccer', league: 'sco.1',
    displayName: 'Scottish Premiership', shortName: 'SPFL', flagEmoji: '🏴󠁧󠁢󠁳󠁣󠁴󠁿',
  );
  static const superLig = SportLeague(
    id: 'superlig', sport: 'soccer', league: 'tur.1',
    displayName: 'Süper Lig', shortName: 'Süper', flagEmoji: '🇹🇷',
  );
  static const greekSuper = SportLeague(
    id: 'greeksuper', sport: 'soccer', league: 'gre.1',
    displayName: 'Super League Greece', shortName: 'SLG', flagEmoji: '🇬🇷',
  );
  static const austrianBL = SportLeague(
    id: 'austrianbl', sport: 'soccer', league: 'aut.1',
    displayName: 'Austrian Bundesliga', shortName: 'ÖBL', flagEmoji: '🇦🇹',
  );
  static const swissSL = SportLeague(
    id: 'swisssl', sport: 'soccer', league: 'sui.1',
    displayName: 'Swiss Super League', shortName: 'SSL', flagEmoji: '🇨🇭',
  );
  static const russianPL = SportLeague(
    id: 'russianpl', sport: 'soccer', league: 'rus.1',
    displayName: 'Russian Premier League', shortName: 'RPL', flagEmoji: '🇷🇺',
  );
  static const eliteserien = SportLeague(
    id: 'eliteserien', sport: 'soccer', league: 'nor.1',
    displayName: 'Eliteserien', shortName: 'Elit', flagEmoji: '🇳🇴',
  );
  static const allsvenskan = SportLeague(
    id: 'allsvenskan', sport: 'soccer', league: 'swe.1',
    displayName: 'Allsvenskan', shortName: 'Allsv', flagEmoji: '🇸🇪',
  );
  static const superliga = SportLeague(
    id: 'dksuperliga', sport: 'soccer', league: 'den.1',
    displayName: 'Superliga', shortName: 'SuL', flagEmoji: '🇩🇰',
  );
  static const czechLiga = SportLeague(
    id: 'czechliga', sport: 'soccer', league: 'cze.1',
    displayName: 'Czech First League', shortName: 'CFL', flagEmoji: '🇨🇿',
  );

  // MARK: - Americas
  static const mls = SportLeague(
    id: 'mls', sport: 'soccer', league: 'usa.1',
    displayName: 'MLS', shortName: 'MLS', flagEmoji: '🇺🇸',
  );
  static const uslChamp = SportLeague(
    id: 'uslchamp', sport: 'soccer', league: 'usa.usl.1',
    displayName: 'USL Championship', shortName: 'USL', flagEmoji: '🇺🇸',
  );
  static const ligaMX = SportLeague(
    id: 'ligamx', sport: 'soccer', league: 'mex.1',
    displayName: 'Liga MX', shortName: 'Liga MX', flagEmoji: '🇲🇽',
  );
  static const ligaExpansion = SportLeague(
    id: 'ligaexp', sport: 'soccer', league: 'mex.2',
    displayName: 'Liga de Expansión MX', shortName: 'Exp MX', flagEmoji: '🇲🇽',
  );
  static const brasileirao = SportLeague(
    id: 'brasileirao', sport: 'soccer', league: 'bra.1',
    displayName: 'Brasileirão', shortName: 'BSA', flagEmoji: '🇧🇷',
  );
  static const ligaProfesional = SportLeague(
    id: 'ligapro', sport: 'soccer', league: 'arg.1',
    displayName: 'Liga Profesional', shortName: 'LPA', flagEmoji: '🇦🇷',
  );
  static const colombianPrimera = SportLeague(
    id: 'colprimera', sport: 'soccer', league: 'col.1',
    displayName: 'Categoría Primera A', shortName: 'Col A', flagEmoji: '🇨🇴',
  );
  static const chileanPrimera = SportLeague(
    id: 'chilprimera', sport: 'soccer', league: 'chi.1',
    displayName: 'Primera División', shortName: 'Chi 1', flagEmoji: '🇨🇱',
  );
  static const libertadores = SportLeague(
    id: 'libertadores', sport: 'soccer', league: 'conmebol.libertadores',
    displayName: 'Copa Libertadores', shortName: 'Lib', flagEmoji: '🌎',
  );
  static const sudamericana = SportLeague(
    id: 'sudamericana', sport: 'soccer', league: 'conmebol.sudamericana',
    displayName: 'Copa Sudamericana', shortName: 'Sud', flagEmoji: '🌎',
  );
  static const concacafCL = SportLeague(
    id: 'concacafcl', sport: 'soccer', league: 'concacaf.champions',
    displayName: 'Concacaf Champions Cup', shortName: 'CCC', flagEmoji: '🌎',
  );
  static const goldCup = SportLeague(
    id: 'goldcup', sport: 'soccer', league: 'concacaf.gold',
    displayName: 'Gold Cup', shortName: 'Gold', flagEmoji: '🌎',
  );

  // MARK: - Asia & Oceania
  static const saudiPL = SportLeague(
    id: 'saudipl', sport: 'soccer', league: 'sau.1',
    displayName: 'Saudi Pro League', shortName: 'SPL', flagEmoji: '🇸🇦',
  );
  static const aLeague = SportLeague(
    id: 'aleague', sport: 'soccer', league: 'aus.1',
    displayName: 'A-League Men', shortName: 'A-Lg', flagEmoji: '🇦🇺',
  );
  static const jLeague = SportLeague(
    id: 'jleague', sport: 'soccer', league: 'jpn.1',
    displayName: 'J1 League', shortName: 'J1', flagEmoji: '🇯🇵',
  );
  static const csl = SportLeague(
    id: 'csl', sport: 'soccer', league: 'chn.1',
    displayName: 'Chinese Super League', shortName: 'CSL', flagEmoji: '🇨🇳',
  );
  static const isl = SportLeague(
    id: 'isl', sport: 'soccer', league: 'ind.1',
    displayName: 'Indian Super League', shortName: 'ISL', flagEmoji: '🇮🇳',
  );

  // MARK: - International Competitions
  static const worldCup = SportLeague(
    id: 'worldcup', sport: 'soccer', league: 'fifa.world',
    displayName: 'FIFA World Cup', shortName: 'WC', flagEmoji: '🌍',
  );
  static const clubWorldCup = SportLeague(
    id: 'cwc', sport: 'soccer', league: 'fifa.cwc',
    displayName: 'FIFA Club World Cup', shortName: 'CWC', flagEmoji: '🌍',
  );
  static const friendlies = SportLeague(
    id: 'friendlies', sport: 'soccer', league: 'fifa.friendly',
    displayName: 'International Friendlies', shortName: 'Friendly', flagEmoji: '🌍',
  );

  // MARK: - Women's Football
  static const nwsl = SportLeague(
    id: 'nwsl', sport: 'soccer', league: 'usa.nwsl',
    displayName: 'NWSL', shortName: 'NWSL', flagEmoji: '🇺🇸',
  );

  // MARK: - Collections
  static const List<SportLeague> top5 = [epl, laLiga, serieA, bundesliga, ligue1];

  static const List<SportLeague> uefaClub = [championsLeague, europaLeague];

  static const List<SportLeague> england = [epl, championship, leagueOne, leagueTwo, faCup, carabaoCup];

  static const List<SportLeague> spain = [laLiga, laLiga2, copaDelRey];

  static const List<SportLeague> germany = [bundesliga, bundesliga2, dfbPokal];

  static const List<SportLeague> italy = [serieA, serieB, coppaItalia];

  static const List<SportLeague> france = [ligue1, ligue2, coupeDeFrance];

  static const List<SportLeague> otherEurope = [
    primeiraLiga, eredivisie, belgianPro, scottishPrem, superLig, greekSuper,
    austrianBL, swissSL, russianPL, eliteserien, allsvenskan, superliga, czechLiga,
  ];

  static const List<SportLeague> northAmerica = [
    mls, uslChamp, usOpenCup, ligaMX, ligaExpansion, concacafCL, goldCup,
  ];

  static const List<SportLeague> southAmerica = [
    brasileirao, ligaProfesional, colombianPrimera, chileanPrimera,
    libertadores, sudamericana,
  ];

  static const List<SportLeague> asiaOceania = [saudiPL, aLeague, jLeague, csl, isl];

  static const List<SportLeague> international = [worldCup, clubWorldCup, friendlies];

  static const List<SportLeague> allMen = [
    // Top 5
    epl, laLiga, serieA, bundesliga, ligue1,
    // Second divisions
    championship, leagueOne, leagueTwo, laLiga2, bundesliga2, serieB, ligue2,
    // Other Europe
    primeiraLiga, eredivisie, belgianPro, scottishPrem, superLig, greekSuper,
    austrianBL, swissSL, russianPL, eliteserien, allsvenskan, superliga, czechLiga,
    // Americas
    mls, uslChamp, ligaMX, ligaExpansion, brasileirao, ligaProfesional, colombianPrimera, chileanPrimera,
    // Asia & Oceania
    saudiPL, aLeague, jLeague, csl, isl,
    // UEFA Club
    championsLeague, europaLeague,
  ];

  static const List<SportLeague> allWomen = [nwsl];

  static List<SportLeague> get all => [...allMen, ...allWomen];

  static List<SportLeague> get allWithCups => [
    ...allMen,
    ...allWomen,
    // Domestic cups
    faCup, carabaoCup, copaDelRey, dfbPokal, coppaItalia, coupeDeFrance, usOpenCup,
    // UEFA National
    nationsLeague, euro,
    // CONMEBOL
    libertadores, sudamericana,
    // CONCACAF
    concacafCL, goldCup,
    // FIFA
    worldCup, clubWorldCup, friendlies,
  ];
}
