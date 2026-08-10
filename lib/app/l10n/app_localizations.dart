import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of L10n
/// returned by `L10n.of(context)`.
///
/// Applications need to include `L10n.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: L10n.localizationsDelegates,
///   supportedLocales: L10n.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the L10n.supportedLocales
/// property.
abstract class L10n {
  L10n(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static L10n of(BuildContext context) {
    return Localizations.of<L10n>(context, L10n)!;
  }

  static const LocalizationsDelegate<L10n> delegate = _L10nDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en')
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Shapes Game'**
  String get appTitle;

  /// No description provided for @tagline.
  ///
  /// In en, this message translates to:
  /// **'Line up three. Three ways to win.'**
  String get tagline;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @playOffline.
  ///
  /// In en, this message translates to:
  /// **'Play Offline'**
  String get playOffline;

  /// No description provided for @playOnline.
  ///
  /// In en, this message translates to:
  /// **'Play Online'**
  String get playOnline;

  /// No description provided for @passAndPlay.
  ///
  /// In en, this message translates to:
  /// **'Pass & Play'**
  String get passAndPlay;

  /// No description provided for @vsComputer.
  ///
  /// In en, this message translates to:
  /// **'Vs Computer'**
  String get vsComputer;

  /// No description provided for @quickMatch.
  ///
  /// In en, this message translates to:
  /// **'Quick Match'**
  String get quickMatch;

  /// No description provided for @playWithFriend.
  ///
  /// In en, this message translates to:
  /// **'Play with a Friend'**
  String get playWithFriend;

  /// No description provided for @privateRoom.
  ///
  /// In en, this message translates to:
  /// **'Private Room'**
  String get privateRoom;

  /// No description provided for @resumeGame.
  ///
  /// In en, this message translates to:
  /// **'Resume Game'**
  String get resumeGame;

  /// No description provided for @friends.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get friends;

  /// No description provided for @chats.
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get chats;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @leaderboard.
  ///
  /// In en, this message translates to:
  /// **'Leaderboard'**
  String get leaderboard;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @tutorial.
  ///
  /// In en, this message translates to:
  /// **'How to Play'**
  String get tutorial;

  /// No description provided for @puzzles.
  ///
  /// In en, this message translates to:
  /// **'Puzzles'**
  String get puzzles;

  /// No description provided for @players.
  ///
  /// In en, this message translates to:
  /// **'Players'**
  String get players;

  /// No description provided for @difficulty.
  ///
  /// In en, this message translates to:
  /// **'Difficulty'**
  String get difficulty;

  /// No description provided for @opponents.
  ///
  /// In en, this message translates to:
  /// **'Opponents'**
  String get opponents;

  /// No description provided for @advanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get advanced;

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @playerCountLabel.
  ///
  /// In en, this message translates to:
  /// **'{count} players'**
  String playerCountLabel(int count);

  /// No description provided for @youPlusBots.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{you + 1 bot} other{you + {count} bots}}'**
  String youPlusBots(int count);

  /// No description provided for @difficultyEasy.
  ///
  /// In en, this message translates to:
  /// **'Easy'**
  String get difficultyEasy;

  /// No description provided for @difficultyMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get difficultyMedium;

  /// No description provided for @difficultyHard.
  ///
  /// In en, this message translates to:
  /// **'Hard'**
  String get difficultyHard;

  /// No description provided for @difficultyVeryHard.
  ///
  /// In en, this message translates to:
  /// **'Very Hard'**
  String get difficultyVeryHard;

  /// No description provided for @difficultyMaster.
  ///
  /// In en, this message translates to:
  /// **'Master'**
  String get difficultyMaster;

  /// No description provided for @difficultyEasyDesc.
  ///
  /// In en, this message translates to:
  /// **'Learning the ropes'**
  String get difficultyEasyDesc;

  /// No description provided for @difficultyMediumDesc.
  ///
  /// In en, this message translates to:
  /// **'Solid casual play'**
  String get difficultyMediumDesc;

  /// No description provided for @difficultyHardDesc.
  ///
  /// In en, this message translates to:
  /// **'Punishes mistakes'**
  String get difficultyHardDesc;

  /// No description provided for @difficultyVeryHardDesc.
  ///
  /// In en, this message translates to:
  /// **'Rarely slips'**
  String get difficultyVeryHardDesc;

  /// No description provided for @difficultyMasterDesc.
  ///
  /// In en, this message translates to:
  /// **'Near perfect'**
  String get difficultyMasterDesc;

  /// No description provided for @turnTimer.
  ///
  /// In en, this message translates to:
  /// **'Turn timer'**
  String get turnTimer;

  /// No description provided for @timerOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get timerOff;

  /// No description provided for @timerSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds}s'**
  String timerSeconds(int seconds);

  /// No description provided for @winConditions.
  ///
  /// In en, this message translates to:
  /// **'Win conditions'**
  String get winConditions;

  /// No description provided for @conditionSameSize.
  ///
  /// In en, this message translates to:
  /// **'Same size in a line'**
  String get conditionSameSize;

  /// No description provided for @conditionOrdered.
  ///
  /// In en, this message translates to:
  /// **'Ascending or descending'**
  String get conditionOrdered;

  /// No description provided for @conditionConcentric.
  ///
  /// In en, this message translates to:
  /// **'All three in one spot'**
  String get conditionConcentric;

  /// No description provided for @conditionsAtLeastOne.
  ///
  /// In en, this message translates to:
  /// **'Keep at least one win condition on.'**
  String get conditionsAtLeastOne;

  /// No description provided for @teamsMode.
  ///
  /// In en, this message translates to:
  /// **'Teams (2 vs 2)'**
  String get teamsMode;

  /// No description provided for @yourColour.
  ///
  /// In en, this message translates to:
  /// **'Your colour'**
  String get yourColour;

  /// No description provided for @colourRed.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get colourRed;

  /// No description provided for @colourBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get colourBlue;

  /// No description provided for @colourGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get colourGreen;

  /// No description provided for @colourYellow.
  ///
  /// In en, this message translates to:
  /// **'Yellow'**
  String get colourYellow;

  /// No description provided for @sizeSmall.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get sizeSmall;

  /// No description provided for @sizeMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get sizeMedium;

  /// No description provided for @sizeLarge.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get sizeLarge;

  /// No description provided for @yourTurn.
  ///
  /// In en, this message translates to:
  /// **'Your turn'**
  String get yourTurn;

  /// No description provided for @seatTurn.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s turn'**
  String seatTurn(String name);

  /// No description provided for @thinking.
  ///
  /// In en, this message translates to:
  /// **'Thinking…'**
  String get thinking;

  /// No description provided for @youWin.
  ///
  /// In en, this message translates to:
  /// **'You win!'**
  String get youWin;

  /// No description provided for @youLose.
  ///
  /// In en, this message translates to:
  /// **'You lose'**
  String get youLose;

  /// No description provided for @seatWins.
  ///
  /// In en, this message translates to:
  /// **'{name} wins!'**
  String seatWins(String name);

  /// No description provided for @itsADraw.
  ///
  /// In en, this message translates to:
  /// **'It\'s a draw'**
  String get itsADraw;

  /// No description provided for @doubleWin.
  ///
  /// In en, this message translates to:
  /// **'Double win!'**
  String get doubleWin;

  /// No description provided for @winSameSize.
  ///
  /// In en, this message translates to:
  /// **'Same size!'**
  String get winSameSize;

  /// No description provided for @winOrdered.
  ///
  /// In en, this message translates to:
  /// **'Ascending!'**
  String get winOrdered;

  /// No description provided for @winConcentric.
  ///
  /// In en, this message translates to:
  /// **'Concentric!'**
  String get winConcentric;

  /// No description provided for @rematch.
  ///
  /// In en, this message translates to:
  /// **'Rematch'**
  String get rematch;

  /// No description provided for @analyze.
  ///
  /// In en, this message translates to:
  /// **'Analyze'**
  String get analyze;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @resign.
  ///
  /// In en, this message translates to:
  /// **'Resign'**
  String get resign;

  /// No description provided for @resignConfirm.
  ///
  /// In en, this message translates to:
  /// **'Resign this game?'**
  String get resignConfirm;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @hint.
  ///
  /// In en, this message translates to:
  /// **'Hint'**
  String get hint;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @resume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resume;

  /// No description provided for @newGame.
  ///
  /// In en, this message translates to:
  /// **'New Game'**
  String get newGame;

  /// No description provided for @quitGame.
  ///
  /// In en, this message translates to:
  /// **'Quit game'**
  String get quitGame;

  /// No description provided for @quitConfirm.
  ///
  /// In en, this message translates to:
  /// **'Leave this game? Your progress will be lost.'**
  String get quitConfirm;

  /// No description provided for @hintWinsNow.
  ///
  /// In en, this message translates to:
  /// **'This wins the game.'**
  String get hintWinsNow;

  /// No description provided for @hintBlocks.
  ///
  /// In en, this message translates to:
  /// **'Block this or you lose next turn.'**
  String get hintBlocks;

  /// No description provided for @hintFork.
  ///
  /// In en, this message translates to:
  /// **'This creates two threats at once.'**
  String get hintFork;

  /// No description provided for @hintThreat.
  ///
  /// In en, this message translates to:
  /// **'This sets up a winning move.'**
  String get hintThreat;

  /// No description provided for @hintPositional.
  ///
  /// In en, this message translates to:
  /// **'A solid developing move.'**
  String get hintPositional;

  /// No description provided for @noPiecesLeft.
  ///
  /// In en, this message translates to:
  /// **'No {size} pieces left'**
  String noPiecesLeft(String size);

  /// No description provided for @slotTaken.
  ///
  /// In en, this message translates to:
  /// **'That spot is taken'**
  String get slotTaken;

  /// No description provided for @notYourTurn.
  ///
  /// In en, this message translates to:
  /// **'Not your turn'**
  String get notYourTurn;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @continueAsGuest.
  ///
  /// In en, this message translates to:
  /// **'Continue as guest'**
  String get continueAsGuest;

  /// No description provided for @signInToPlayOnline.
  ///
  /// In en, this message translates to:
  /// **'Sign in to play online'**
  String get signInToPlayOnline;

  /// No description provided for @displayName.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get displayName;

  /// No description provided for @chooseAvatar.
  ///
  /// In en, this message translates to:
  /// **'Choose an avatar'**
  String get chooseAvatar;

  /// No description provided for @saveProfile.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveProfile;

  /// No description provided for @guest.
  ///
  /// In en, this message translates to:
  /// **'Guest'**
  String get guest;

  /// No description provided for @online.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get online;

  /// No description provided for @offline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get offline;

  /// No description provided for @away.
  ///
  /// In en, this message translates to:
  /// **'Away'**
  String get away;

  /// No description provided for @inGame.
  ///
  /// In en, this message translates to:
  /// **'In a game'**
  String get inGame;

  /// No description provided for @watch.
  ///
  /// In en, this message translates to:
  /// **'Watch'**
  String get watch;

  /// No description provided for @invite.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get invite;

  /// No description provided for @spectating.
  ///
  /// In en, this message translates to:
  /// **'Spectating'**
  String get spectating;

  /// No description provided for @searchingForPlayers.
  ///
  /// In en, this message translates to:
  /// **'Searching for players…'**
  String get searchingForPlayers;

  /// No description provided for @searchingWidening.
  ///
  /// In en, this message translates to:
  /// **'Widening the search…'**
  String get searchingWidening;

  /// No description provided for @addingComputerPlayer.
  ///
  /// In en, this message translates to:
  /// **'Adding a computer player'**
  String get addingComputerPlayer;

  /// No description provided for @waitingForPlayers.
  ///
  /// In en, this message translates to:
  /// **'Waiting for players…'**
  String get waitingForPlayers;

  /// No description provided for @roomCode.
  ///
  /// In en, this message translates to:
  /// **'Room code'**
  String get roomCode;

  /// No description provided for @createRoom.
  ///
  /// In en, this message translates to:
  /// **'Create room'**
  String get createRoom;

  /// No description provided for @joinRoom.
  ///
  /// In en, this message translates to:
  /// **'Join room'**
  String get joinRoom;

  /// No description provided for @enterRoomCode.
  ///
  /// In en, this message translates to:
  /// **'Enter room code'**
  String get enterRoomCode;

  /// No description provided for @shareRoomCode.
  ///
  /// In en, this message translates to:
  /// **'Share this code with your friends'**
  String get shareRoomCode;

  /// No description provided for @invalidRoomCode.
  ///
  /// In en, this message translates to:
  /// **'That code isn\'t valid or has expired'**
  String get invalidRoomCode;

  /// No description provided for @roomFull.
  ///
  /// In en, this message translates to:
  /// **'That room is full'**
  String get roomFull;

  /// No description provided for @startWithBots.
  ///
  /// In en, this message translates to:
  /// **'Start with bots'**
  String get startWithBots;

  /// No description provided for @publicMatch.
  ///
  /// In en, this message translates to:
  /// **'Public match'**
  String get publicMatch;

  /// No description provided for @lookingForOpponent.
  ///
  /// In en, this message translates to:
  /// **'Looking for an opponent'**
  String get lookingForOpponent;

  /// No description provided for @cancelSearch.
  ///
  /// In en, this message translates to:
  /// **'Cancel search'**
  String get cancelSearch;

  /// No description provided for @leaveLobby.
  ///
  /// In en, this message translates to:
  /// **'Leave lobby'**
  String get leaveLobby;

  /// No description provided for @inviteFriends.
  ///
  /// In en, this message translates to:
  /// **'Invite friends'**
  String get inviteFriends;

  /// No description provided for @inviteShareText.
  ///
  /// In en, this message translates to:
  /// **'Join my Shapes Game room!\nCode: {code}\n{link}'**
  String inviteShareText(String code, String link);

  /// No description provided for @inviteSent.
  ///
  /// In en, this message translates to:
  /// **'Invite sent to {name}'**
  String inviteSent(String name);

  /// No description provided for @invitedYouToPlay.
  ///
  /// In en, this message translates to:
  /// **'Invited you to a game'**
  String get invitedYouToPlay;

  /// No description provided for @joinGame.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get joinGame;

  /// No description provided for @noFriendsOnline.
  ///
  /// In en, this message translates to:
  /// **'No friends online right now'**
  String get noFriendsOnline;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @edited.
  ///
  /// In en, this message translates to:
  /// **'edited'**
  String get edited;

  /// No description provided for @editMessage.
  ///
  /// In en, this message translates to:
  /// **'Edit message'**
  String get editMessage;

  /// No description provided for @deleteMessageConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this message?'**
  String get deleteMessageConfirm;

  /// No description provided for @editWindowClosed.
  ///
  /// In en, this message translates to:
  /// **'Messages can only be edited for 15 minutes'**
  String get editWindowClosed;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @opponentLeft.
  ///
  /// In en, this message translates to:
  /// **'{name} left the game'**
  String opponentLeft(String name);

  /// No description provided for @leaveGameForfeits.
  ///
  /// In en, this message translates to:
  /// **'Leaving forfeits the game. Your opponent wins.'**
  String get leaveGameForfeits;

  /// No description provided for @roomClosed.
  ///
  /// In en, this message translates to:
  /// **'This room was closed'**
  String get roomClosed;

  /// No description provided for @opponentDisconnectedWin.
  ///
  /// In en, this message translates to:
  /// **'{name} disconnected — you win'**
  String opponentDisconnectedWin(String name);

  /// No description provided for @waitingForRematch.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the other players…'**
  String get waitingForRematch;

  /// No description provided for @playAgain.
  ///
  /// In en, this message translates to:
  /// **'Play again'**
  String get playAgain;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get copied;

  /// No description provided for @youAreHost.
  ///
  /// In en, this message translates to:
  /// **'You\'re the host'**
  String get youAreHost;

  /// No description provided for @openSeat.
  ///
  /// In en, this message translates to:
  /// **'Open seat'**
  String get openSeat;

  /// No description provided for @seatsFilled.
  ///
  /// In en, this message translates to:
  /// **'{filled} of {total} seats filled'**
  String seatsFilled(int filled, int total);

  /// No description provided for @waitingLongOfferBots.
  ///
  /// In en, this message translates to:
  /// **'Taking a while? Start now against bots.'**
  String get waitingLongOfferBots;

  /// No description provided for @onlineNow.
  ///
  /// In en, this message translates to:
  /// **'Online now'**
  String get onlineNow;

  /// No description provided for @errorSignIn.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign you in — check your connection'**
  String get errorSignIn;

  /// No description provided for @errorPermission.
  ///
  /// In en, this message translates to:
  /// **'The server refused that action'**
  String get errorPermission;

  /// No description provided for @startNow.
  ///
  /// In en, this message translates to:
  /// **'Start now'**
  String get startNow;

  /// No description provided for @reconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get reconnecting;

  /// No description provided for @opponentDisconnected.
  ///
  /// In en, this message translates to:
  /// **'{name} disconnected'**
  String opponentDisconnected(String name);

  /// No description provided for @waitingForOpponent.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {name}…'**
  String waitingForOpponent(String name);

  /// No description provided for @moveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send your move — tap to retry'**
  String get moveFailed;

  /// No description provided for @gameEnded.
  ///
  /// In en, this message translates to:
  /// **'This game has ended'**
  String get gameEnded;

  /// No description provided for @addFriend.
  ///
  /// In en, this message translates to:
  /// **'Add friend'**
  String get addFriend;

  /// No description provided for @friendCode.
  ///
  /// In en, this message translates to:
  /// **'Friend code'**
  String get friendCode;

  /// No description provided for @yourFriendCode.
  ///
  /// In en, this message translates to:
  /// **'Your friend code'**
  String get yourFriendCode;

  /// No description provided for @enterFriendCode.
  ///
  /// In en, this message translates to:
  /// **'Enter a friend code'**
  String get enterFriendCode;

  /// No description provided for @searchByName.
  ///
  /// In en, this message translates to:
  /// **'Search by name'**
  String get searchByName;

  /// No description provided for @recentOpponents.
  ///
  /// In en, this message translates to:
  /// **'Recent opponents'**
  String get recentOpponents;

  /// No description provided for @friendRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get friendRequests;

  /// No description provided for @accept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get accept;

  /// No description provided for @decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get decline;

  /// No description provided for @requestSent.
  ///
  /// In en, this message translates to:
  /// **'Request sent'**
  String get requestSent;

  /// No description provided for @noFriendsYet.
  ///
  /// In en, this message translates to:
  /// **'No friends yet. Share your code to add some.'**
  String get noFriendsYet;

  /// No description provided for @removeFriend.
  ///
  /// In en, this message translates to:
  /// **'Remove friend'**
  String get removeFriend;

  /// No description provided for @block.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get block;

  /// No description provided for @unblock.
  ///
  /// In en, this message translates to:
  /// **'Unblock'**
  String get unblock;

  /// No description provided for @report.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get report;

  /// No description provided for @message.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get message;

  /// No description provided for @sendMessage.
  ///
  /// In en, this message translates to:
  /// **'Send a message'**
  String get sendMessage;

  /// No description provided for @typeAMessage.
  ///
  /// In en, this message translates to:
  /// **'Type a message…'**
  String get typeAMessage;

  /// No description provided for @noMessagesYet.
  ///
  /// In en, this message translates to:
  /// **'No messages yet'**
  String get noMessagesYet;

  /// No description provided for @emotesOnly.
  ///
  /// In en, this message translates to:
  /// **'Emotes only — add each other as friends to chat'**
  String get emotesOnly;

  /// No description provided for @slowDown.
  ///
  /// In en, this message translates to:
  /// **'Slow down a moment'**
  String get slowDown;

  /// No description provided for @stats.
  ///
  /// In en, this message translates to:
  /// **'Stats'**
  String get stats;

  /// No description provided for @gamesPlayed.
  ///
  /// In en, this message translates to:
  /// **'Played'**
  String get gamesPlayed;

  /// No description provided for @gamesWon.
  ///
  /// In en, this message translates to:
  /// **'Won'**
  String get gamesWon;

  /// No description provided for @winRate.
  ///
  /// In en, this message translates to:
  /// **'Win rate'**
  String get winRate;

  /// No description provided for @currentStreak.
  ///
  /// In en, this message translates to:
  /// **'Streak'**
  String get currentStreak;

  /// No description provided for @bestStreak.
  ///
  /// In en, this message translates to:
  /// **'Best streak'**
  String get bestStreak;

  /// No description provided for @rating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get rating;

  /// No description provided for @byPlayerCount.
  ///
  /// In en, this message translates to:
  /// **'By player count'**
  String get byPlayerCount;

  /// No description provided for @byWinCondition.
  ///
  /// In en, this message translates to:
  /// **'By win condition'**
  String get byWinCondition;

  /// No description provided for @gameHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get gameHistory;

  /// No description provided for @noGamesYet.
  ///
  /// In en, this message translates to:
  /// **'No games played yet'**
  String get noGamesYet;

  /// No description provided for @sound.
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get sound;

  /// No description provided for @music.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get music;

  /// No description provided for @haptics.
  ///
  /// In en, this message translates to:
  /// **'Vibration'**
  String get haptics;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @colourblindMode.
  ///
  /// In en, this message translates to:
  /// **'Colourblind marks'**
  String get colourblindMode;

  /// No description provided for @colourblindModeDesc.
  ///
  /// In en, this message translates to:
  /// **'Add a shape mark to every piece'**
  String get colourblindModeDesc;

  /// No description provided for @reduceMotion.
  ///
  /// In en, this message translates to:
  /// **'Reduce motion'**
  String get reduceMotion;

  /// No description provided for @presenceVisibility.
  ///
  /// In en, this message translates to:
  /// **'Show when I\'m online'**
  String get presenceVisibility;

  /// No description provided for @allowStrangerChat.
  ///
  /// In en, this message translates to:
  /// **'Allow chat with strangers'**
  String get allowStrangerChat;

  /// No description provided for @allowStrangerChatDesc.
  ///
  /// In en, this message translates to:
  /// **'Off by default. Emotes always work.'**
  String get allowStrangerChatDesc;

  /// No description provided for @allowSpectators.
  ///
  /// In en, this message translates to:
  /// **'Let friends watch my games'**
  String get allowSpectators;

  /// No description provided for @deleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get deleteAccount;

  /// No description provided for @deleteAccountConfirm.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes your profile, stats and friends. This cannot be undone.'**
  String get deleteAccountConfirm;

  /// No description provided for @privacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicy;

  /// No description provided for @termsOfService.
  ///
  /// In en, this message translates to:
  /// **'Terms of service'**
  String get termsOfService;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @tutorialStep1Title.
  ///
  /// In en, this message translates to:
  /// **'Place a piece'**
  String get tutorialStep1Title;

  /// No description provided for @tutorialStep1Body.
  ///
  /// In en, this message translates to:
  /// **'Tap a size in your tray, then tap a square.'**
  String get tutorialStep1Body;

  /// No description provided for @tutorialStep2Title.
  ///
  /// In en, this message translates to:
  /// **'Three of the same size'**
  String get tutorialStep2Title;

  /// No description provided for @tutorialStep2Body.
  ///
  /// In en, this message translates to:
  /// **'Complete the row with your third small piece.'**
  String get tutorialStep2Body;

  /// No description provided for @tutorialStep3Title.
  ///
  /// In en, this message translates to:
  /// **'Small, medium, large'**
  String get tutorialStep3Title;

  /// No description provided for @tutorialStep3Body.
  ///
  /// In en, this message translates to:
  /// **'Three in a line, growing in order, also wins.'**
  String get tutorialStep3Body;

  /// No description provided for @tutorialStep4Title.
  ///
  /// In en, this message translates to:
  /// **'All three in one spot'**
  String get tutorialStep4Title;

  /// No description provided for @tutorialStep4Body.
  ///
  /// In en, this message translates to:
  /// **'Nest all three of your sizes in the same square.'**
  String get tutorialStep4Body;

  /// No description provided for @tutorialStep5Title.
  ///
  /// In en, this message translates to:
  /// **'Block your opponent'**
  String get tutorialStep5Title;

  /// No description provided for @tutorialStep5Body.
  ///
  /// In en, this message translates to:
  /// **'Red wins next turn. Stop them.'**
  String get tutorialStep5Body;

  /// No description provided for @tutorialComplete.
  ///
  /// In en, this message translates to:
  /// **'You\'re ready to play.'**
  String get tutorialComplete;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorGeneric;

  /// No description provided for @errorNoConnection.
  ///
  /// In en, this message translates to:
  /// **'No connection'**
  String get errorNoConnection;

  /// No description provided for @errorTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get errorTryAgain;
}

class _L10nDelegate extends LocalizationsDelegate<L10n> {
  const _L10nDelegate();

  @override
  Future<L10n> load(Locale locale) {
    return SynchronousFuture<L10n>(lookupL10n(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_L10nDelegate old) => false;
}

L10n lookupL10n(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return L10nAr();
    case 'en':
      return L10nEn();
  }

  throw FlutterError(
      'L10n.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
