/// Uygulamanın ikon seti: tek aile, tek yer.
///
/// Material'ın yuvarlatılmış ikonları her Flutter uygulamasında aynı; Dizge'yi
/// "hazır şablon" gibi gösteren şeylerden biri buydu (Taste planı T10). Yerine
/// **Phosphor** geldi: ince, eşit çizgili "regular" ağırlık; dolu hâl yalnız
/// bir durumu anlatırken (tamamlandı, sabitlendi, önemli) kullanılır ve adı
/// `Fill` ile biter.
///
/// Ekranlar Phosphor'u doğrudan çağırmaz, buradan okur. Böylece aile ya da
/// ağırlık bir gün değişirse tek dosya değişir.
library;

import 'package:phosphor_flutter/phosphor_flutter.dart';

abstract final class Ic {
  static const androidLogo = PhosphorIconsRegular.androidLogo;
  static const arrowClockwise = PhosphorIconsRegular.arrowClockwise;
  static const arrowCounterClockwise =
      PhosphorIconsRegular.arrowCounterClockwise;
  static const arrowDownLeft = PhosphorIconsRegular.arrowDownLeft;
  static const arrowLeft = PhosphorIconsRegular.arrowLeft;
  static const arrowUUpLeft = PhosphorIconsRegular.arrowUUpLeft;
  static const arrowUUpRight = PhosphorIconsRegular.arrowUUpRight;
  static const arrowUpRight = PhosphorIconsRegular.arrowUpRight;
  static const arrowsClockwise = PhosphorIconsRegular.arrowsClockwise;
  static const arrowsInLineVertical = PhosphorIconsRegular.arrowsInLineVertical;
  static const arrowsOutLineVertical =
      PhosphorIconsRegular.arrowsOutLineVertical;
  static const article = PhosphorIconsRegular.article;
  static const batteryFull = PhosphorIconsRegular.batteryFull;
  static const bell = PhosphorIconsRegular.bell;
  static const bellRinging = PhosphorIconsRegular.bellRinging;
  static const bellSlash = PhosphorIconsRegular.bellSlash;
  static const broom = PhosphorIconsRegular.broom;
  static const cake = PhosphorIconsRegular.cake;
  static const cakeFill = PhosphorIconsFill.cake;
  static const calendar = PhosphorIconsRegular.calendar;
  static const calendarBlank = PhosphorIconsRegular.calendarBlank;
  static const calendarCheck = PhosphorIconsRegular.calendarCheck;
  static const calendarDot = PhosphorIconsRegular.calendarDot;
  static const calendarPlus = PhosphorIconsRegular.calendarPlus;
  static const calendarX = PhosphorIconsRegular.calendarX;
  static const cardsThree = PhosphorIconsRegular.cardsThree;
  static const caretDoubleLeft = PhosphorIconsRegular.caretDoubleLeft;
  static const caretDoubleRight = PhosphorIconsRegular.caretDoubleRight;
  static const caretDown = PhosphorIconsRegular.caretDown;
  static const caretLeft = PhosphorIconsRegular.caretLeft;
  static const caretRight = PhosphorIconsRegular.caretRight;
  static const caretUp = PhosphorIconsRegular.caretUp;
  static const caretUpDown = PhosphorIconsRegular.caretUpDown;
  static const chartLineUp = PhosphorIconsRegular.chartLineUp;
  static const check = PhosphorIconsRegular.check;
  static const checkCircle = PhosphorIconsRegular.checkCircle;
  static const checkCircleFill = PhosphorIconsFill.checkCircle;
  static const circle = PhosphorIconsRegular.circle;
  static const circleHalf = PhosphorIconsRegular.circleHalf;
  static const clock = PhosphorIconsRegular.clock;
  static const cloudCheck = PhosphorIconsRegular.cloudCheck;
  static const cloudSlash = PhosphorIconsRegular.cloudSlash;
  static const columns = PhosphorIconsRegular.columns;
  static const copy = PhosphorIconsRegular.copy;
  static const scissors = PhosphorIconsRegular.scissors;
  static const desktop = PhosphorIconsRegular.desktop;
  static const dotsThree = PhosphorIconsRegular.dotsThree;
  static const downloadSimple = PhosphorIconsRegular.downloadSimple;
  static const envelopeSimple = PhosphorIconsRegular.envelopeSimple;
  static const equals = PhosphorIconsRegular.equals;
  static const eye = PhosphorIconsRegular.eye;
  static const eyeSlash = PhosphorIconsRegular.eyeSlash;
  static const fileText = PhosphorIconsRegular.fileText;
  static const flagFill = PhosphorIconsFill.flag;
  static const flameFill = PhosphorIconsFill.flame;
  static const info = PhosphorIconsRegular.info;
  static const key = PhosphorIconsRegular.key;
  static const keyboard = PhosphorIconsRegular.keyboard;
  static const lightning = PhosphorIconsRegular.lightning;
  static const link = PhosphorIconsRegular.link;
  static const linkBreak = PhosphorIconsRegular.linkBreak;
  static const list = PhosphorIconsRegular.list;
  static const listChecks = PhosphorIconsRegular.listChecks;
  static const listPlus = PhosphorIconsRegular.listPlus;
  static const lock = PhosphorIconsRegular.lock;
  static const lockOpen = PhosphorIconsRegular.lockOpen;
  static const magicWand = PhosphorIconsRegular.magicWand;
  static const magnifyingGlass = PhosphorIconsRegular.magnifyingGlass;
  static const mapPin = PhosphorIconsRegular.mapPin;
  static const moon = PhosphorIconsRegular.moon;
  static const moonStars = PhosphorIconsRegular.moonStars;
  static const notePencil = PhosphorIconsRegular.notePencil;
  static const notepad = PhosphorIconsRegular.notepad;
  static const palette = PhosphorIconsRegular.palette;
  static const paperPlaneTilt = PhosphorIconsRegular.paperPlaneTilt;
  static const paperPlaneRight = PhosphorIconsRegular.paperPlaneRight;
  static const password = PhosphorIconsRegular.password;
  static const pencilLine = PhosphorIconsRegular.pencilLine;
  static const pencilSimple = PhosphorIconsRegular.pencilSimple;
  static const percent = PhosphorIconsRegular.percent;
  static const plus = PhosphorIconsRegular.plus;
  static const pushPin = PhosphorIconsRegular.pushPin;
  static const pushPinFill = PhosphorIconsFill.pushPin;
  static const radioButtonFill = PhosphorIconsFill.radioButton;
  static const repeat = PhosphorIconsRegular.repeat;
  static const repeatOnce = PhosphorIconsRegular.repeatOnce;
  static const scribble = PhosphorIconsRegular.scribble;
  static const sealCheck = PhosphorIconsRegular.sealCheck;
  static const sealCheckFill = PhosphorIconsFill.sealCheck;
  static const signIn = PhosphorIconsRegular.signIn;
  static const signOut = PhosphorIconsRegular.signOut;
  static const slidersHorizontal = PhosphorIconsRegular.slidersHorizontal;
  static const sparkle = PhosphorIconsRegular.sparkle;
  static const squaresFour = PhosphorIconsRegular.squaresFour;
  static const starAndCrescent = PhosphorIconsRegular.starAndCrescent;
  static const starAndCrescentFill = PhosphorIconsFill.starAndCrescent;
  static const starFill = PhosphorIconsFill.star;
  static const sun = PhosphorIconsRegular.sun;
  static const tag = PhosphorIconsRegular.tag;
  static const target = PhosphorIconsRegular.target;
  static const timer = PhosphorIconsRegular.timer;
  static const trash = PhosphorIconsRegular.trash;
  static const trashSimple = PhosphorIconsRegular.trashSimple;
  static const tray = PhosphorIconsRegular.tray;
  static const user = PhosphorIconsRegular.user;
  static const userSwitch = PhosphorIconsRegular.userSwitch;
  static const users = PhosphorIconsRegular.users;
  static const usersThree = PhosphorIconsRegular.usersThree;
  static const warning = PhosphorIconsRegular.warning;
  static const warningCircle = PhosphorIconsRegular.warningCircle;
  static const x = PhosphorIconsRegular.x;
  static const xCircle = PhosphorIconsRegular.xCircle;
}
