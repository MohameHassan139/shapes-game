// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class L10nEn extends L10n {
  L10nEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Shapes Game';

  @override
  String get tagline => 'Line up three. Three ways to win.';

  @override
  String get play => 'Play';

  @override
  String get playOffline => 'Play Offline';

  @override
  String get playOnline => 'Play Online';

  @override
  String get passAndPlay => 'Pass & Play';

  @override
  String get vsComputer => 'Vs Computer';

  @override
  String get quickMatch => 'Quick Match';

  @override
  String get playWithFriend => 'Play with a Friend';

  @override
  String get privateRoom => 'Private Room';

  @override
  String get resumeGame => 'Resume Game';

  @override
  String get friends => 'Friends';

  @override
  String get chats => 'Chats';

  @override
  String get profile => 'Profile';

  @override
  String get leaderboard => 'Leaderboard';

  @override
  String get settings => 'Settings';

  @override
  String get tutorial => 'How to Play';

  @override
  String get puzzles => 'Puzzles';

  @override
  String get players => 'Players';

  @override
  String get difficulty => 'Difficulty';

  @override
  String get opponents => 'Opponents';

  @override
  String get advanced => 'Advanced';

  @override
  String get start => 'Start';

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get back => 'Back';

  @override
  String get confirm => 'Confirm';

  @override
  String get retry => 'Retry';

  @override
  String get ok => 'OK';

  @override
  String get done => 'Done';

  @override
  String get skip => 'Skip';

  @override
  String get next => 'Next';

  @override
  String playerCountLabel(int count) {
    return '$count players';
  }

  @override
  String youPlusBots(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'you + $count bots',
      one: 'you + 1 bot',
    );
    return '$_temp0';
  }

  @override
  String get difficultyEasy => 'Easy';

  @override
  String get difficultyMedium => 'Medium';

  @override
  String get difficultyHard => 'Hard';

  @override
  String get difficultyVeryHard => 'Very Hard';

  @override
  String get difficultyMaster => 'Master';

  @override
  String get difficultyEasyDesc => 'Learning the ropes';

  @override
  String get difficultyMediumDesc => 'Solid casual play';

  @override
  String get difficultyHardDesc => 'Punishes mistakes';

  @override
  String get difficultyVeryHardDesc => 'Rarely slips';

  @override
  String get difficultyMasterDesc => 'Near perfect';

  @override
  String get turnTimer => 'Turn timer';

  @override
  String get timerOff => 'Off';

  @override
  String timerSeconds(int seconds) {
    return '${seconds}s';
  }

  @override
  String get winConditions => 'Win conditions';

  @override
  String get conditionSameSize => 'Same size in a line';

  @override
  String get conditionOrdered => 'Ascending or descending';

  @override
  String get conditionConcentric => 'All three in one spot';

  @override
  String get conditionsAtLeastOne => 'Keep at least one win condition on.';

  @override
  String get teamsMode => 'Teams (2 vs 2)';

  @override
  String get yourColour => 'Your colour';

  @override
  String get colourRed => 'Red';

  @override
  String get colourBlue => 'Blue';

  @override
  String get colourGreen => 'Green';

  @override
  String get colourYellow => 'Yellow';

  @override
  String get sizeSmall => 'Small';

  @override
  String get sizeMedium => 'Medium';

  @override
  String get sizeLarge => 'Large';

  @override
  String get yourTurn => 'Your turn';

  @override
  String seatTurn(String name) {
    return '$name\'s turn';
  }

  @override
  String get thinking => 'Thinking…';

  @override
  String get youWin => 'You win!';

  @override
  String get youLose => 'You lose';

  @override
  String seatWins(String name) {
    return '$name wins!';
  }

  @override
  String get itsADraw => 'It\'s a draw';

  @override
  String get doubleWin => 'Double win!';

  @override
  String get winSameSize => 'Same size!';

  @override
  String get winOrdered => 'Ascending!';

  @override
  String get winConcentric => 'Concentric!';

  @override
  String get rematch => 'Rematch';

  @override
  String get analyze => 'Analyze';

  @override
  String get share => 'Share';

  @override
  String get home => 'Home';

  @override
  String get resign => 'Resign';

  @override
  String get resignConfirm => 'Resign this game?';

  @override
  String get undo => 'Undo';

  @override
  String get hint => 'Hint';

  @override
  String get pause => 'Pause';

  @override
  String get resume => 'Resume';

  @override
  String get newGame => 'New Game';

  @override
  String get quitGame => 'Quit game';

  @override
  String get quitConfirm => 'Leave this game? Your progress will be lost.';

  @override
  String get hintWinsNow => 'This wins the game.';

  @override
  String get hintBlocks => 'Block this or you lose next turn.';

  @override
  String get hintFork => 'This creates two threats at once.';

  @override
  String get hintThreat => 'This sets up a winning move.';

  @override
  String get hintPositional => 'A solid developing move.';

  @override
  String noPiecesLeft(String size) {
    return 'No $size pieces left';
  }

  @override
  String get slotTaken => 'That spot is taken';

  @override
  String get notYourTurn => 'Not your turn';

  @override
  String get signIn => 'Sign in';

  @override
  String get signOut => 'Sign out';

  @override
  String get continueAsGuest => 'Continue as guest';

  @override
  String get signInToPlayOnline => 'Sign in to play online';

  @override
  String get displayName => 'Display name';

  @override
  String get chooseAvatar => 'Choose an avatar';

  @override
  String get saveProfile => 'Save';

  @override
  String get guest => 'Guest';

  @override
  String get online => 'Online';

  @override
  String get offline => 'Offline';

  @override
  String get away => 'Away';

  @override
  String get inGame => 'In a game';

  @override
  String get watch => 'Watch';

  @override
  String get invite => 'Invite';

  @override
  String get spectating => 'Spectating';

  @override
  String get searchingForPlayers => 'Searching for players…';

  @override
  String get searchingWidening => 'Widening the search…';

  @override
  String get addingComputerPlayer => 'Adding a computer player';

  @override
  String get waitingForPlayers => 'Waiting for players…';

  @override
  String get roomCode => 'Room code';

  @override
  String get createRoom => 'Create room';

  @override
  String get joinRoom => 'Join room';

  @override
  String get enterRoomCode => 'Enter room code';

  @override
  String get shareRoomCode => 'Share this code with your friends';

  @override
  String get invalidRoomCode => 'That code isn\'t valid or has expired';

  @override
  String get roomFull => 'That room is full';

  @override
  String get startWithBots => 'Start with bots';

  @override
  String get publicMatch => 'Public match';

  @override
  String get lookingForOpponent => 'Looking for an opponent';

  @override
  String get cancelSearch => 'Cancel search';

  @override
  String get leaveLobby => 'Leave lobby';

  @override
  String get inviteFriends => 'Invite friends';

  @override
  String inviteShareText(String code, String link) {
    return 'Join my Shapes Game room!\nCode: $code\n$link';
  }

  @override
  String inviteSent(String name) {
    return 'Invite sent to $name';
  }

  @override
  String get invitedYouToPlay => 'Invited you to a game';

  @override
  String get joinGame => 'Join';

  @override
  String get noFriendsOnline => 'No friends online right now';

  @override
  String get edit => 'Edit';

  @override
  String get delete => 'Delete';

  @override
  String get edited => 'edited';

  @override
  String get editMessage => 'Edit message';

  @override
  String get deleteMessageConfirm => 'Delete this message?';

  @override
  String get editWindowClosed => 'Messages can only be edited for 15 minutes';

  @override
  String get save => 'Save';

  @override
  String opponentLeft(String name) {
    return '$name left the game';
  }

  @override
  String get leaveGameForfeits =>
      'Leaving forfeits the game. Your opponent wins.';

  @override
  String get roomClosed => 'This room was closed';

  @override
  String opponentDisconnectedWin(String name) {
    return '$name disconnected — you win';
  }

  @override
  String get waitingForRematch => 'Waiting for the other players…';

  @override
  String get playAgain => 'Play again';

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied to clipboard';

  @override
  String get youAreHost => 'You\'re the host';

  @override
  String get openSeat => 'Open seat';

  @override
  String seatsFilled(int filled, int total) {
    return '$filled of $total seats filled';
  }

  @override
  String get waitingLongOfferBots => 'Taking a while? Start now against bots.';

  @override
  String get onlineNow => 'Online now';

  @override
  String get errorSignIn => 'Couldn\'t sign you in — check your connection';

  @override
  String get errorPermission => 'The server refused that action';

  @override
  String get startNow => 'Start now';

  @override
  String get reconnecting => 'Reconnecting…';

  @override
  String opponentDisconnected(String name) {
    return '$name disconnected';
  }

  @override
  String waitingForOpponent(String name) {
    return 'Waiting for $name…';
  }

  @override
  String get moveFailed => 'Couldn\'t send your move — tap to retry';

  @override
  String get gameEnded => 'This game has ended';

  @override
  String get addFriend => 'Add friend';

  @override
  String get friendCode => 'Friend code';

  @override
  String get yourFriendCode => 'Your friend code';

  @override
  String get enterFriendCode => 'Enter a friend code';

  @override
  String get searchByName => 'Search by name';

  @override
  String get recentOpponents => 'Recent opponents';

  @override
  String get friendRequests => 'Requests';

  @override
  String get accept => 'Accept';

  @override
  String get decline => 'Decline';

  @override
  String get requestSent => 'Request sent';

  @override
  String get noFriendsYet => 'No friends yet. Share your code to add some.';

  @override
  String get removeFriend => 'Remove friend';

  @override
  String get block => 'Block';

  @override
  String get unblock => 'Unblock';

  @override
  String get report => 'Report';

  @override
  String get message => 'Message';

  @override
  String get sendMessage => 'Send a message';

  @override
  String get typeAMessage => 'Type a message…';

  @override
  String get noMessagesYet => 'No messages yet';

  @override
  String get emotesOnly => 'Emotes only — add each other as friends to chat';

  @override
  String get slowDown => 'Slow down a moment';

  @override
  String get stats => 'Stats';

  @override
  String get gamesPlayed => 'Played';

  @override
  String get gamesWon => 'Won';

  @override
  String get winRate => 'Win rate';

  @override
  String get currentStreak => 'Streak';

  @override
  String get bestStreak => 'Best streak';

  @override
  String get rating => 'Rating';

  @override
  String get byPlayerCount => 'By player count';

  @override
  String get byWinCondition => 'By win condition';

  @override
  String get gameHistory => 'History';

  @override
  String get noGamesYet => 'No games played yet';

  @override
  String get sound => 'Sound';

  @override
  String get music => 'Music';

  @override
  String get haptics => 'Vibration';

  @override
  String get language => 'Language';

  @override
  String get theme => 'Theme';

  @override
  String get colourblindMode => 'Colourblind marks';

  @override
  String get colourblindModeDesc => 'Add a shape mark to every piece';

  @override
  String get reduceMotion => 'Reduce motion';

  @override
  String get presenceVisibility => 'Show when I\'m online';

  @override
  String get allowStrangerChat => 'Allow chat with strangers';

  @override
  String get allowStrangerChatDesc => 'Off by default. Emotes always work.';

  @override
  String get allowSpectators => 'Let friends watch my games';

  @override
  String get deleteAccount => 'Delete account';

  @override
  String get deleteAccountConfirm =>
      'This permanently deletes your profile, stats and friends. This cannot be undone.';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get termsOfService => 'Terms of service';

  @override
  String get about => 'About';

  @override
  String get tutorialStep1Title => 'Place a piece';

  @override
  String get tutorialStep1Body => 'Tap a size in your tray, then tap a square.';

  @override
  String get tutorialStep2Title => 'Three of the same size';

  @override
  String get tutorialStep2Body =>
      'Complete the row with your third small piece.';

  @override
  String get tutorialStep3Title => 'Small, medium, large';

  @override
  String get tutorialStep3Body =>
      'Three in a line, growing in order, also wins.';

  @override
  String get tutorialStep4Title => 'All three in one spot';

  @override
  String get tutorialStep4Body =>
      'Nest all three of your sizes in the same square.';

  @override
  String get tutorialStep5Title => 'Block your opponent';

  @override
  String get tutorialStep5Body => 'Red wins next turn. Stop them.';

  @override
  String get tutorialComplete => 'You\'re ready to play.';

  @override
  String get errorGeneric => 'Something went wrong';

  @override
  String get errorNoConnection => 'No connection';

  @override
  String get errorTryAgain => 'Try again';
}
