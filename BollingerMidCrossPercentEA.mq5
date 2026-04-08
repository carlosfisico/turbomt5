#property copyright "CARR"
#property version   "1.568"
#property strict

// Last modified: 2026-04-07 17:13 CST -0600

#include <Trade/Trade.mqh>

CTrade trade;

input int                BollingerPeriod       = 20;
input double             BollingerDeviation    = 2.0;
input int                BollingerShift        = 0;
input int                TradingTimeframeMinutes = 1;
input ENUM_APPLIED_PRICE AppliedPrice          = PRICE_CLOSE;
input double             LotSize               = 0.10;
input int                StopLossPoints        = 500;
input int                TakeProfitPoints      = 0;
input bool               UseStopLoss           = false;
input bool               UseTakeProfit         = false;
input bool               UseBollingerPercentTarget = true;
input double             PercentToUpper        = 0.90;
input double             PercentToLower        = 0.90;
input double             ManualTradeTP_USD    = 0.10;
input double             ManualTradeTPStep_USD = 0.05;
input double             ManualTPAdjustStepPrice = 0.10;
input double             ManualBuyEntryOffsetPrice = 0.10;
input double             BreakEvenPercentFromMiddle = 0.20;
input double             ProfitLockTriggerPercent   = 0.50;
input double             ProfitLockPercentFromCenter = 0.25;
input int                RSIPeriod            = 14;
input int                MACDFastEMA          = 12;
input int                MACDSlowEMA          = 26;
input int                MACDSignalSMA        = 9;
input int                SignalScoreThreshold_M1 = 8;
input int                SignalScoreThreshold_M5 = 7;
input int                SignalScoreThreshold_M15 = 6;
input int                AvgCandleLookback     = 50;
input int                VolumeLookbackBars    = 50;
input int                TrendLookbackBars     = 10;
input double             TrendSlopeThreshold   = 1.50;
input double             RangeWidthThreshold   = 4.00;
input bool               AllowTradingInRange   = false;
input bool               AllowReverseAtTarget  = false;
input bool               SimulationMode        = true;
input bool               SendSimulationAlerts  = true;
input bool               PlaySimulationSound   = true;
input bool               StartPanelMinimized   = false;
input bool               StartTradingPaused    = true;
input ulong              MagicNumber           = 20260406;
input int                SlippagePoints        = 20;
input bool               OnePositionAtATime    = true;
input bool               CloseOnOppositeCross  = true;

int      g_bandsHandle       = INVALID_HANDLE;
datetime g_lastBarTime       = 0;
datetime g_lastSignalBarTime = 0;
bool     g_simBuyOpen        = false;
bool     g_simSellOpen       = false;
double   g_simBuyEntry       = 0.0;
double   g_simSellEntry      = 0.0;
double   g_simBuySL          = 0.0;
double   g_simSellSL         = 0.0;
double   g_simBuyTP          = 0.0;
double   g_simSellTP         = 0.0;
bool     g_buyTrailActive    = false;
bool     g_sellTrailActive   = false;
bool     g_buyProfitLockDone = false;
bool     g_sellProfitLockDone = false;
bool     g_buyDisableBandTarget = false;
bool     g_sellDisableBandTarget = false;
bool     g_buyManualMoveToBE = false;
bool     g_sellManualMoveToBE = false;
string   g_lastSimulationAlert = "Sin alertas";
string   g_panelPrefix       = "BBCP_PANEL_";
bool     g_panelMinimized    = false;
bool     g_runtimeSimulationMode = true;
bool     g_isPaused          = false;
bool     g_exitAtBEArmed     = false;
int      g_runtimeTFMinutes  = 1;
double   g_runtimeManualTPUsd = 0.10;
double   g_runtimeLotSize     = 0.10;
double   g_lastPanelUpper     = 0.0;
double   g_lastPanelMiddle    = 0.0;
double   g_lastPanelLower     = 0.0;
bool     g_hasLastPanelBands  = false;

bool IsNewBar();
bool ReadBands(const int startShift,
               const int count,
               double &upper[],
               double &middle[],
               double &lower[]);
bool ReadBandsWithFallback(const int preferredShift,
                           const int count,
                           double &upper[],
                           double &middle[],
                           double &lower[]);
bool ReadBandsFromHandle(const int handle,
                         const int startShift,
                         const int count,
                         double &upper[],
                         double &middle[],
                         double &lower[]);
double GetAppliedPriceValue(const MqlRates &rate);
bool ReadPanelBands(double &upper,
                    double &middle,
                    double &lower);
bool ReadBandsForTimeframe(const ENUM_TIMEFRAMES timeframe,
                           const int startShift,
                           double &upper,
                           double &middle,
                           double &lower);
bool DetectBullishCross(const double prevClose,
                        const double currClose,
                        const double prevMiddle,
                        const double currMiddle);
bool DetectBearishCross(const double prevClose,
                        const double currClose,
                        const double prevMiddle,
                        const double currMiddle);
double CalculateBuyTarget(const double upperBand, const double middleBand);
double CalculateSellTarget(const double lowerBand, const double middleBand);
bool HasOpenPosition(const ENUM_POSITION_TYPE type);
bool HasAnyOpenPosition();
bool GetPositionTicketByType(const ENUM_POSITION_TYPE type, ulong &ticket);
bool OpenBuy(const string reason);
bool OpenSell(const string reason);
bool ClosePositionByTicket(const ulong ticket, const string reason);
void NotifySimulation(const string message);
bool CloseBuyPosition(const string reason);
bool CloseSellPosition(const string reason);
void ManageManualBreakEvenAtZero();
double CalculateProfitTargetPrice(const ENUM_ORDER_TYPE orderType,
                                  const double entryPrice,
                                  const double volume,
                                  const double targetProfit);
double CalculateProfitLevelPrice(const ENUM_ORDER_TYPE orderType,
                                 const double entryPrice,
                                 const double volume,
                                 const double targetProfit);
double CalculateBuyBreakEvenTrigger(const double upperBand, const double middleBand);
double CalculateSellBreakEvenTrigger(const double lowerBand, const double middleBand);
double CalculateBuyProfitLockTrigger(const double upperBand, const double middleBand);
double CalculateSellProfitLockTrigger(const double lowerBand, const double middleBand);
double CalculateAverageCandleSize();
double CalculateAverageVolume();
double GetCurrentBarVolume();
string GetVolumeState(double currentVolume, double averageVolume);
string BuildVolumeStatsLine();
string BuildRecentVolumeLine();
double CalculateTargetProfitLabelValue(const ENUM_POSITION_TYPE type, const double targetPrice);
void ManageBreakEven(const double upperBand, const double middleBand, const double lowerBand);
void ManageProfitLock(const double upperBand, const double middleBand, const double lowerBand);
void ManageTrailingAfterBE();
string DetectMarketState();
string GetMarketStateLabel();
double CalculateAverageCandleSizeForTimeframe(const ENUM_TIMEFRAMES timeframe);
string GetTimeframeBias(const ENUM_TIMEFRAMES timeframe);
bool ReadRSIValue(const ENUM_TIMEFRAMES timeframe, const int shift, double &value);
bool ReadMACDValues(const ENUM_TIMEFRAMES timeframe, const int shift, double &mainValue, double &signalValue);
int GetSignalScoreThresholdForTimeframe(const ENUM_TIMEFRAMES timeframe);
string BuildTradeSetupLineForTimeframe(const ENUM_TIMEFRAMES timeframe);
string BuildTradeSetupLine();
bool IsTradingBlockedByRange();
void CreatePanel();
void UpdatePanel();
void CleanupPanel();
void UpdateTargetMarkers(const double targetSell, const double targetBuy);
void UpdateTradePnlLabel();
void UpdateClockLabel();
double GetActiveTradeTPPrice();
bool AdjustOpenTradeTP(const bool increase);
void SetPanelVisibility(const bool visible);
void SetPanelLabel(const string name,
                   const int x,
                   const int y,
                   const string text,
                   const color textColor,
                   const int fontSize = 9);
void ManagePositions();
void ProcessClosedBarSignals();
bool ValidatePercentInputs();
ENUM_TIMEFRAMES GetTradingTimeframe();
void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam);
bool IsSimulationMode();
bool RebuildBandsHandle();

int OnInit()
{
   if(!ValidatePercentInputs())
      return(INIT_FAILED);

   g_runtimeTFMinutes = TradingTimeframeMinutes;
   g_runtimeManualTPUsd = ManualTradeTP_USD;
   g_runtimeLotSize = LotSize;
   ENUM_TIMEFRAMES tf = GetTradingTimeframe();

   g_bandsHandle = iBands(_Symbol,
                          tf,
                          BollingerPeriod,
                          BollingerShift,
                          BollingerDeviation,
                          AppliedPrice);

   if(g_bandsHandle == INVALID_HANDLE)
   {
      Print("Init error: unable to create iBands handle. Error=", GetLastError());
      return(INIT_FAILED);
   }

   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(SlippagePoints);
   g_panelMinimized = StartPanelMinimized;
   g_runtimeSimulationMode = SimulationMode;
   g_isPaused = StartTradingPaused;
   CreatePanel();
   UpdatePanel();

   Print("BollingerMidCrossPercentEA initialized on ", _Symbol, " TF=", EnumToString(tf));
   if(IsSimulationMode())
      Print("SimulationMode enabled: EA will only print/alert simulated actions");
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   CleanupPanel();
   if(g_bandsHandle != INVALID_HANDLE)
      IndicatorRelease(g_bandsHandle);
}

void OnTick()
{
   UpdatePanel();
   if(g_isPaused)
   {
      ManageManualBreakEvenAtZero();
      return;
   }
   ManagePositions();

   if(IsNewBar())
      ProcessClosedBarSignals();
}

bool ValidatePercentInputs()
{
   if(TradingTimeframeMinutes != 1 && TradingTimeframeMinutes != 5 && TradingTimeframeMinutes != 15)
   {
      Print("Init error: TradingTimeframeMinutes must be 1, 5 or 15");
      return false;
   }

   if(PercentToUpper < 0.0 || PercentToUpper > 1.0)
   {
      Print("Init error: PercentToUpper must be between 0.0 and 1.0");
      return false;
   }

   if(PercentToLower < 0.0 || PercentToLower > 1.0)
   {
      Print("Init error: PercentToLower must be between 0.0 and 1.0");
      return false;
   }

   if(BreakEvenPercentFromMiddle < 0.0 || BreakEvenPercentFromMiddle > 1.0)
   {
      Print("Init error: BreakEvenPercentFromMiddle must be between 0.0 and 1.0");
      return false;
   }

   if(ProfitLockTriggerPercent < 0.0 || ProfitLockTriggerPercent > 1.0)
   {
      Print("Init error: ProfitLockTriggerPercent must be between 0.0 and 1.0");
      return false;
   }

   if(ProfitLockPercentFromCenter < 0.0 || ProfitLockPercentFromCenter > 1.0)
   {
      Print("Init error: ProfitLockPercentFromCenter must be between 0.0 and 1.0");
      return false;
   }

   if(LotSize <= 0.0)
   {
      Print("Init error: LotSize must be greater than zero");
      return false;
   }

   if(AvgCandleLookback <= 0)
   {
      Print("Init error: AvgCandleLookback must be greater than zero");
      return false;
   }

   if(VolumeLookbackBars <= 0)
   {
      Print("Init error: VolumeLookbackBars must be greater than zero");
      return false;
   }

   if(TrendLookbackBars <= 0)
   {
      Print("Init error: TrendLookbackBars must be greater than zero");
      return false;
   }

   return true;
}

ENUM_TIMEFRAMES GetTradingTimeframe()
{
   if(g_runtimeTFMinutes == 5)
      return PERIOD_M5;
   if(g_runtimeTFMinutes == 15)
      return PERIOD_M15;
   return PERIOD_M1;
}

bool RebuildBandsHandle()
{
   if(g_bandsHandle != INVALID_HANDLE)
   {
      IndicatorRelease(g_bandsHandle);
      g_bandsHandle = INVALID_HANDLE;
   }

   ENUM_TIMEFRAMES tf = GetTradingTimeframe();
   g_bandsHandle = iBands(_Symbol,
                          tf,
                          BollingerPeriod,
                          BollingerShift,
                          BollingerDeviation,
                          AppliedPrice);

   if(g_bandsHandle == INVALID_HANDLE)
   {
      Print("Runtime error: unable to create iBands handle. Error=", GetLastError());
      return false;
   }

   g_lastBarTime = 0;
   g_lastSignalBarTime = 0;
   Print("Trading timeframe changed to ", EnumToString(tf));
   return true;
}

void CreatePanel()
{
   string bg = g_panelPrefix + "BG";
   if(!ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0))
      return;

   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, 20);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, 309);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, 326);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, clrDimGray);
   ObjectSetInteger(0, bg, OBJPROP_BACK, false);
   ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, bg, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, bg, OBJPROP_ZORDER, 0);

   string controlsBg = g_panelPrefix + "CONTROLS_BG";
   if(ObjectFind(0, controlsBg) < 0)
      ObjectCreate(0, controlsBg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, controlsBg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, controlsBg, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, controlsBg, OBJPROP_YDISTANCE, 332);
   ObjectSetInteger(0, controlsBg, OBJPROP_XSIZE, 980);
   ObjectSetInteger(0, controlsBg, OBJPROP_YSIZE, 28);
   ObjectSetInteger(0, controlsBg, OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, controlsBg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, controlsBg, OBJPROP_COLOR, clrDimGray);
   ObjectSetInteger(0, controlsBg, OBJPROP_BACK, false);
   ObjectSetInteger(0, controlsBg, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, controlsBg, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, controlsBg, OBJPROP_HIDDEN, false);
   ObjectSetInteger(0, controlsBg, OBJPROP_ZORDER, 0);

   string controlsBg2 = g_panelPrefix + "CONTROLS_BG2";
   if(ObjectFind(0, controlsBg2) < 0)
      ObjectCreate(0, controlsBg2, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, controlsBg2, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, controlsBg2, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, controlsBg2, OBJPROP_YDISTANCE, 362);
   ObjectSetInteger(0, controlsBg2, OBJPROP_XSIZE, 980);
   ObjectSetInteger(0, controlsBg2, OBJPROP_YSIZE, 24);
   ObjectSetInteger(0, controlsBg2, OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, controlsBg2, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, controlsBg2, OBJPROP_COLOR, clrDimGray);
   ObjectSetInteger(0, controlsBg2, OBJPROP_BACK, false);
   ObjectSetInteger(0, controlsBg2, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, controlsBg2, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, controlsBg2, OBJPROP_HIDDEN, false);
   ObjectSetInteger(0, controlsBg2, OBJPROP_ZORDER, 0);

   string controlsBgMid = g_panelPrefix + "CONTROLS_MID";
   if(ObjectFind(0, controlsBgMid) < 0)
      ObjectCreate(0, controlsBgMid, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_YDISTANCE, 326);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_XSIZE, 0);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_YSIZE, 0);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_COLOR, clrDimGray);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_BACK, false);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, controlsBgMid, OBJPROP_ZORDER, 0);

   string controlsBgLeft = g_panelPrefix + "CONTROLS_LEFT";
   if(ObjectFind(0, controlsBgLeft) < 0)
      ObjectCreate(0, controlsBgLeft, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_YDISTANCE, 386);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_XSIZE, 220);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_YSIZE, 24);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_COLOR, clrDimGray);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_BACK, false);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_HIDDEN, false);
   ObjectSetInteger(0, controlsBgLeft, OBJPROP_ZORDER, 0);

   string controlsBgTF = g_panelPrefix + "CONTROLS_TF";
   if(ObjectFind(0, controlsBgTF) < 0)
      ObjectCreate(0, controlsBgTF, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_XDISTANCE, 620);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_YDISTANCE, 20);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_XSIZE, 170);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_YSIZE, 24);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_COLOR, clrDimGray);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_BACK, false);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_HIDDEN, false);
   ObjectSetInteger(0, controlsBgTF, OBJPROP_ZORDER, 0);

   string toggle = g_panelPrefix + "TOGGLE";
   if(ObjectFind(0, toggle) < 0)
      ObjectCreate(0, toggle, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, toggle, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, toggle, OBJPROP_XDISTANCE, 277);
   ObjectSetInteger(0, toggle, OBJPROP_YDISTANCE, 24);
   ObjectSetInteger(0, toggle, OBJPROP_XSIZE, 28);
   ObjectSetInteger(0, toggle, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, toggle, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, toggle, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, toggle, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, toggle, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, toggle, OBJPROP_HIDDEN, false);

   string pauseBtn = g_panelPrefix + "PAUSE";
   if(ObjectFind(0, pauseBtn) < 0)
      ObjectCreate(0, pauseBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, pauseBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, pauseBtn, OBJPROP_XDISTANCE, 44);
   ObjectSetInteger(0, pauseBtn, OBJPROP_YDISTANCE, 389);
   ObjectSetInteger(0, pauseBtn, OBJPROP_XSIZE, 70);
   ObjectSetInteger(0, pauseBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, pauseBtn, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, pauseBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, pauseBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, pauseBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, pauseBtn, OBJPROP_HIDDEN, false);

   string simBtn = g_panelPrefix + "SIMMODE";
   if(ObjectFind(0, simBtn) < 0)
      ObjectCreate(0, simBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, simBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, simBtn, OBJPROP_XDISTANCE, 120);
   ObjectSetInteger(0, simBtn, OBJPROP_YDISTANCE, 389);
   ObjectSetInteger(0, simBtn, OBJPROP_XSIZE, 95);
   ObjectSetInteger(0, simBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, simBtn, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, simBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, simBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, simBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, simBtn, OBJPROP_HIDDEN, false);

   string buyBtn = g_panelPrefix + "MANBUY";
   if(ObjectFind(0, buyBtn) < 0)
      ObjectCreate(0, buyBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, buyBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, buyBtn, OBJPROP_XDISTANCE, 44);
   ObjectSetInteger(0, buyBtn, OBJPROP_YDISTANCE, 338);
   ObjectSetInteger(0, buyBtn, OBJPROP_XSIZE, 52);
   ObjectSetInteger(0, buyBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, buyBtn, OBJPROP_BGCOLOR, clrDarkGreen);
   ObjectSetInteger(0, buyBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, buyBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, buyBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, buyBtn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, buyBtn, OBJPROP_TEXT, "BUY");

   string sellBtn = g_panelPrefix + "MANSELL";
   if(ObjectFind(0, sellBtn) < 0)
      ObjectCreate(0, sellBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, sellBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, sellBtn, OBJPROP_XDISTANCE, 102);
   ObjectSetInteger(0, sellBtn, OBJPROP_YDISTANCE, 338);
   ObjectSetInteger(0, sellBtn, OBJPROP_XSIZE, 52);
   ObjectSetInteger(0, sellBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, sellBtn, OBJPROP_BGCOLOR, clrFireBrick);
   ObjectSetInteger(0, sellBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, sellBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, sellBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, sellBtn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, sellBtn, OBJPROP_TEXT, "SELL");

   string closeBtn = g_panelPrefix + "MANCLOSE";
   if(ObjectFind(0, closeBtn) < 0)
      ObjectCreate(0, closeBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, closeBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, closeBtn, OBJPROP_XDISTANCE, 160);
   ObjectSetInteger(0, closeBtn, OBJPROP_YDISTANCE, 338);
   ObjectSetInteger(0, closeBtn, OBJPROP_XSIZE, 52);
   ObjectSetInteger(0, closeBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, closeBtn, OBJPROP_BGCOLOR, clrDarkSlateGray);
   ObjectSetInteger(0, closeBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, closeBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, closeBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, closeBtn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, closeBtn, OBJPROP_TEXT, "CLOSE");

   string closeRevBtn = g_panelPrefix + "MANCLOSEREV";
   if(ObjectFind(0, closeRevBtn) < 0)
      ObjectCreate(0, closeRevBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, closeRevBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, closeRevBtn, OBJPROP_XDISTANCE, 218);
   ObjectSetInteger(0, closeRevBtn, OBJPROP_YDISTANCE, 338);
   ObjectSetInteger(0, closeRevBtn, OBJPROP_XSIZE, 86);
   ObjectSetInteger(0, closeRevBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, closeRevBtn, OBJPROP_BGCOLOR, clrDarkSlateBlue);
   ObjectSetInteger(0, closeRevBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, closeRevBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, closeRevBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, closeRevBtn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, closeRevBtn, OBJPROP_TEXT, "CLOSE REV");

   string beBtn = g_panelPrefix + "EXITBE";
   if(ObjectFind(0, beBtn) < 0)
      ObjectCreate(0, beBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, beBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, beBtn, OBJPROP_XDISTANCE, 310);
   ObjectSetInteger(0, beBtn, OBJPROP_YDISTANCE, 338);
   ObjectSetInteger(0, beBtn, OBJPROP_XSIZE, 92);
   ObjectSetInteger(0, beBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, beBtn, OBJPROP_BGCOLOR, clrSlateBlue);
   ObjectSetInteger(0, beBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, beBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, beBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, beBtn, OBJPROP_HIDDEN, false);

   string tpDownBtn = g_panelPrefix + "TPDOWN";
   if(ObjectFind(0, tpDownBtn) < 0)
      ObjectCreate(0, tpDownBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, tpDownBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, tpDownBtn, OBJPROP_XDISTANCE, 44);
   ObjectSetInteger(0, tpDownBtn, OBJPROP_YDISTANCE, 365);
   ObjectSetInteger(0, tpDownBtn, OBJPROP_XSIZE, 26);
   ObjectSetInteger(0, tpDownBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, tpDownBtn, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, tpDownBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, tpDownBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, tpDownBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, tpDownBtn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, tpDownBtn, OBJPROP_TEXT, "-");

   string tpUpBtn = g_panelPrefix + "TPUP";
   if(ObjectFind(0, tpUpBtn) < 0)
      ObjectCreate(0, tpUpBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, tpUpBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, tpUpBtn, OBJPROP_XDISTANCE, 74);
   ObjectSetInteger(0, tpUpBtn, OBJPROP_YDISTANCE, 365);
   ObjectSetInteger(0, tpUpBtn, OBJPROP_XSIZE, 26);
   ObjectSetInteger(0, tpUpBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, tpUpBtn, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, tpUpBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, tpUpBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, tpUpBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, tpUpBtn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, tpUpBtn, OBJPROP_TEXT, "+");

   string lotDownBtn = g_panelPrefix + "LOTDOWN";
   if(ObjectFind(0, lotDownBtn) < 0)
      ObjectCreate(0, lotDownBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, lotDownBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, lotDownBtn, OBJPROP_XDISTANCE, 660);
   ObjectSetInteger(0, lotDownBtn, OBJPROP_YDISTANCE, 365);
   ObjectSetInteger(0, lotDownBtn, OBJPROP_XSIZE, 26);
   ObjectSetInteger(0, lotDownBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, lotDownBtn, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, lotDownBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, lotDownBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, lotDownBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, lotDownBtn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, lotDownBtn, OBJPROP_TEXT, "-");

   string lotUpBtn = g_panelPrefix + "LOTUP";
   if(ObjectFind(0, lotUpBtn) < 0)
      ObjectCreate(0, lotUpBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, lotUpBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, lotUpBtn, OBJPROP_XDISTANCE, 865);
   ObjectSetInteger(0, lotUpBtn, OBJPROP_YDISTANCE, 365);
   ObjectSetInteger(0, lotUpBtn, OBJPROP_XSIZE, 26);
   ObjectSetInteger(0, lotUpBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, lotUpBtn, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, lotUpBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, lotUpBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, lotUpBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, lotUpBtn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, lotUpBtn, OBJPROP_TEXT, "+");

   string tf1Btn = g_panelPrefix + "TF1";
   if(ObjectFind(0, tf1Btn) < 0)
      ObjectCreate(0, tf1Btn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, tf1Btn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, tf1Btn, OBJPROP_XDISTANCE, 637);
   ObjectSetInteger(0, tf1Btn, OBJPROP_YDISTANCE, 23);
   ObjectSetInteger(0, tf1Btn, OBJPROP_XSIZE, 42);
   ObjectSetInteger(0, tf1Btn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, tf1Btn, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, tf1Btn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, tf1Btn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, tf1Btn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, tf1Btn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, tf1Btn, OBJPROP_TEXT, "M1");

   string tf5Btn = g_panelPrefix + "TF5";
   if(ObjectFind(0, tf5Btn) < 0)
      ObjectCreate(0, tf5Btn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, tf5Btn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, tf5Btn, OBJPROP_XDISTANCE, 685);
   ObjectSetInteger(0, tf5Btn, OBJPROP_YDISTANCE, 23);
   ObjectSetInteger(0, tf5Btn, OBJPROP_XSIZE, 42);
   ObjectSetInteger(0, tf5Btn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, tf5Btn, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, tf5Btn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, tf5Btn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, tf5Btn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, tf5Btn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, tf5Btn, OBJPROP_TEXT, "M5");

   string tf15Btn = g_panelPrefix + "TF15";
   if(ObjectFind(0, tf15Btn) < 0)
      ObjectCreate(0, tf15Btn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, tf15Btn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, tf15Btn, OBJPROP_XDISTANCE, 733);
   ObjectSetInteger(0, tf15Btn, OBJPROP_YDISTANCE, 23);
   ObjectSetInteger(0, tf15Btn, OBJPROP_XSIZE, 42);
   ObjectSetInteger(0, tf15Btn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, tf15Btn, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, tf15Btn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, tf15Btn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, tf15Btn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, tf15Btn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, tf15Btn, OBJPROP_TEXT, "M15");

   string tpPriceDownBtn = g_panelPrefix + "TPPRICEDOWN";
   if(ObjectFind(0, tpPriceDownBtn) < 0)
      ObjectCreate(0, tpPriceDownBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, tpPriceDownBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, tpPriceDownBtn, OBJPROP_XDISTANCE, 44);
   ObjectSetInteger(0, tpPriceDownBtn, OBJPROP_YDISTANCE, 365);
   ObjectSetInteger(0, tpPriceDownBtn, OBJPROP_XSIZE, 26);
   ObjectSetInteger(0, tpPriceDownBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, tpPriceDownBtn, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, tpPriceDownBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, tpPriceDownBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, tpPriceDownBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, tpPriceDownBtn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, tpPriceDownBtn, OBJPROP_TEXT, "-");

   string tpPriceUpBtn = g_panelPrefix + "TPPRICEUP";
   if(ObjectFind(0, tpPriceUpBtn) < 0)
      ObjectCreate(0, tpPriceUpBtn, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, tpPriceUpBtn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, tpPriceUpBtn, OBJPROP_XDISTANCE, 74);
   ObjectSetInteger(0, tpPriceUpBtn, OBJPROP_YDISTANCE, 365);
   ObjectSetInteger(0, tpPriceUpBtn, OBJPROP_XSIZE, 26);
   ObjectSetInteger(0, tpPriceUpBtn, OBJPROP_YSIZE, 18);
   ObjectSetInteger(0, tpPriceUpBtn, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, tpPriceUpBtn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, tpPriceUpBtn, OBJPROP_BORDER_COLOR, clrSilver);
   ObjectSetInteger(0, tpPriceUpBtn, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, tpPriceUpBtn, OBJPROP_HIDDEN, false);
   ObjectSetString(0, tpPriceUpBtn, OBJPROP_TEXT, "+");
}

bool IsSimulationMode()
{
   return g_runtimeSimulationMode;
}

void SetPanelLabel(const string name,
                   const int x,
                   const int y,
                   const string text,
                   const color textColor,
   const int fontSize)
{
   string objName = g_panelPrefix + name;
   if(ObjectFind(0, objName) < 0)
      ObjectCreate(0, objName, OBJ_LABEL, 0, 0, 0);

   ObjectSetInteger(0, objName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, objName, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, objName, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, objName, OBJPROP_COLOR, textColor);
   ObjectSetInteger(0, objName, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, objName, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, objName, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, objName, OBJPROP_HIDDEN, true);
   ObjectSetString(0, objName, OBJPROP_FONT, "Arial");
   ObjectSetString(0, objName, OBJPROP_TEXT, text);
}

void UpdatePanel()
{
   double panelUpper = 0.0;
   double panelMiddle = 0.0;
   double panelLower = 0.0;
   double priceNow = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double avgCandleSize = CalculateAverageCandleSize();
   double avgVolume = CalculateAverageVolume();
   double currentVolume = GetCurrentBarVolume();
   string volumeState = GetVolumeState(currentVolume, avgVolume);
   string volumeStats = BuildVolumeStatsLine();
   string volumeRecent = BuildRecentVolumeLine();
   string tradeSetup = BuildTradeSetupLine();
   string marketState = DetectMarketState();
   string marketStateLabel = GetMarketStateLabel();
   bool blockedByRange = IsTradingBlockedByRange();
   color stateColor = clrSilver;
   color tradingColor = blockedByRange ? clrTomato : clrLimeGreen;
   string tradingText = blockedByRange ? "Trading bloqueado por rango" : "Trading habilitado";
   string managementText = blockedByRange ? "Gestion de posicion activa" : "Nuevas entradas permitidas";
   color managementColor = blockedByRange ? clrKhaki : clrPaleGreen;
   color volumeColor = clrSilver;
   string tfText = EnumToString(GetTradingTimeframe());
   StringReplace(tfText, "PERIOD_", "");
   string modeText = (IsSimulationMode() ? "SIM" : "TRADING") + " (TF_" + tfText + ")" + (g_isPaused ? " PAUSA" : "");
   color modeColor = IsSimulationMode() ? clrGold : clrLimeGreen;
   string m1Bias = GetTimeframeBias(PERIOD_M1);
   string m5Bias = GetTimeframeBias(PERIOD_M5);
   string m15Bias = GetTimeframeBias(PERIOD_M15);
   color m1Color = (m1Bias == "A") ? clrLimeGreen : ((m1Bias == "B") ? clrTomato : clrWhite);
   color m5Color = (m5Bias == "A") ? clrLimeGreen : ((m5Bias == "B") ? clrTomato : clrWhite);
   color m15Color = (m15Bias == "A") ? clrLimeGreen : ((m15Bias == "B") ? clrTomato : clrWhite);

   UpdateClockLabel();
   UpdateTradePnlLabel();

   if(marketState == "TENDENCIA")
      stateColor = clrLimeGreen;
   else if(marketState == "RANGO")
      stateColor = clrAqua;

   if(volumeState == "MUY ALTO")
      volumeColor = clrLimeGreen;
   else if(volumeState == "ARRIBA DEL PROMEDIO")
      volumeColor = clrPaleGreen;
   else if(volumeState == "MUY BAJO")
      volumeColor = clrTomato;
   else if(volumeState == "DENTRO DEL PROMEDIO")
      volumeColor = clrKhaki;

   ObjectSetString(0, g_panelPrefix + "TOGGLE", OBJPROP_TEXT, g_panelMinimized ? "+" : "-");
   ObjectSetString(0, g_panelPrefix + "PAUSE", OBJPROP_TEXT, g_isPaused ? "REANUDAR" : "PAUSAR");
   ObjectSetString(0, g_panelPrefix + "SIMMODE", OBJPROP_TEXT, IsSimulationMode() ? "A TRADING" : "A SIM");
   ObjectSetString(0, g_panelPrefix + "EXITBE", OBJPROP_TEXT, g_exitAtBEArmed ? "CANCEL BE" : "SALIR BE");
   ObjectSetInteger(0, g_panelPrefix + "TF1", OBJPROP_BGCOLOR, g_runtimeTFMinutes == 1 ? clrDarkGreen : clrDimGray);
   ObjectSetInteger(0, g_panelPrefix + "TF5", OBJPROP_BGCOLOR, g_runtimeTFMinutes == 5 ? clrDarkGreen : clrDimGray);
   ObjectSetInteger(0, g_panelPrefix + "TF15", OBJPROP_BGCOLOR, g_runtimeTFMinutes == 15 ? clrDarkGreen : clrDimGray);
   ObjectSetInteger(0, g_panelPrefix + "BG", OBJPROP_YSIZE, g_panelMinimized ? 72 : 344);
   double activeTradeTP = GetActiveTradeTPPrice();
   bool hasActiveTradeTP = (activeTradeTP > 0.0);
   double activeTradeTPUsd = 0.0;
   if(hasActiveTradeTP)
   {
      if(IsSimulationMode())
      {
         if(g_simBuyOpen)
            activeTradeTPUsd = CalculateTargetProfitLabelValue(POSITION_TYPE_BUY, activeTradeTP);
         else if(g_simSellOpen)
            activeTradeTPUsd = CalculateTargetProfitLabelValue(POSITION_TYPE_SELL, activeTradeTP);
      }
      else
      {
         if(HasOpenPosition(POSITION_TYPE_BUY))
            activeTradeTPUsd = CalculateTargetProfitLabelValue(POSITION_TYPE_BUY, activeTradeTP);
         else if(HasOpenPosition(POSITION_TYPE_SELL))
            activeTradeTPUsd = CalculateTargetProfitLabelValue(POSITION_TYPE_SELL, activeTradeTP);
      }
   }
   if(hasActiveTradeTP)
   {
      ObjectDelete(0, g_panelPrefix + "MANTP");
      SetPanelLabel("TPTITLE", 108, 368,
                    "TP precio: " + DoubleToString(activeTradeTP, _Digits) + " ($" + DoubleToString(activeTradeTPUsd, 2) + ")",
                    clrPaleGreen, 9);
   }
   else
   {
      ObjectDelete(0, g_panelPrefix + "TPTITLE");
      SetPanelLabel("MANTP", 108, 368,
                    "TP USD: " + DoubleToString(g_runtimeManualTPUsd, 2),
                    clrKhaki, 9);
   }
   ObjectSetInteger(0, g_panelPrefix + "TPDOWN", OBJPROP_TIMEFRAMES, hasActiveTradeTP ? OBJ_NO_PERIODS : OBJ_ALL_PERIODS);
   ObjectSetInteger(0, g_panelPrefix + "TPUP", OBJPROP_TIMEFRAMES, hasActiveTradeTP ? OBJ_NO_PERIODS : OBJ_ALL_PERIODS);
   ObjectSetInteger(0, g_panelPrefix + "TPPRICEDOWN", OBJPROP_TIMEFRAMES, hasActiveTradeTP ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
   ObjectSetInteger(0, g_panelPrefix + "TPPRICEUP", OBJPROP_TIMEFRAMES, hasActiveTradeTP ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
   SetPanelLabel("LOTLBL", 694, 368, "Lot: " + DoubleToString(g_runtimeLotSize, 2), clrPaleTurquoise, 9);
   SetPanelLabel("TITLE", 20, 28, "BollingerMidCrossPercentEA", clrWhite, 10);
   SetPanelLabel("MODE", 20, 48, "Modo: " + modeText, modeColor, 10);

   if(g_panelMinimized)
   {
      SetPanelVisibility(false);
      return;
   }

   SetPanelVisibility(true);

   bool bandsReady = ReadPanelBands(panelUpper, panelMiddle, panelLower);
   if(bandsReady)
   {
      g_lastPanelUpper = panelUpper;
      g_lastPanelMiddle = panelMiddle;
      g_lastPanelLower = panelLower;
      g_hasLastPanelBands = true;
   }
   else if(g_hasLastPanelBands)
   {
      panelUpper = g_lastPanelUpper;
      panelMiddle = g_lastPanelMiddle;
      panelLower = g_lastPanelLower;
      bandsReady = true;
   }

   if(!bandsReady)
   {
      SetPanelLabel("STATE", 20, 66, "Estado TF:", clrSilver, 9);
      SetPanelLabel("STATETF", 110, 66, "M1:" + m1Bias, m1Color, 9);
      SetPanelLabel("STATETF5", 170, 66, "M5:" + m5Bias, m5Color, 9);
      SetPanelLabel("STATETF15", 230, 66, "M15:" + m15Bias, m15Color, 9);
      SetPanelLabel("SETUP", 20, 84, tradeSetup, clrKhaki, 9);
      SetPanelLabel("TRADING", 20, 102, tradingText, tradingColor, 9);
      SetPanelLabel("MGMT", 20, 120, managementText, managementColor, 9);
      SetPanelLabel("VSTATE", 20, 138, volumeStats, volumeColor, 9);
      SetPanelLabel("VOLLINE", 20, 156, "Vol prom" + IntegerToString(VolumeLookbackBars) + "/actual: " + DoubleToString(avgVolume, 0) + " / " + DoubleToString(currentVolume, 0), clrSilver, 9);
      SetPanelLabel("VOL5", 20, 174, volumeRecent, clrSilver, 9);
      SetPanelLabel("BBSCI", 20, 192, "BB S/C/I: -- / -- / --", clrSilver, 9);
      SetPanelLabel("TARGETS", 20, 210, DoubleToString(PercentToUpper * 100.0, 0) + "% S / " +
                                     DoubleToString(PercentToLower * 100.0, 0) + "% L: -- / --", clrAqua, 9);
      SetPanelLabel("PCTLOW", 20, 228, "% inferior->media: --", clrPaleTurquoise, 9);
      SetPanelLabel("PCTUP", 20, 246, "% media->superior: --", clrKhaki, 9);
      SetPanelLabel("AVG", 20, 264, "Prom velas " + IntegerToString(AvgCandleLookback) + ": " + DoubleToString(avgCandleSize, _Digits), clrLightGreen, 9);
      SetPanelLabel("LASTA", 20, 282, "Ult alerta:", clrTomato, 9);
      SetPanelLabel("LASTAV", 20, 300, g_lastSimulationAlert, clrWhite, 8);
      return;
   }

   double targetBuy = CalculateBuyTarget(panelUpper, panelMiddle);
   double targetSell = CalculateSellTarget(panelLower, panelMiddle);
   UpdateTargetMarkers(targetSell, targetBuy);
   double lowerToMiddlePct = 0.0;
   double middleToUpperPct = 0.0;
   double lowerRange = panelMiddle - panelLower;
   double upperRange = panelUpper - panelMiddle;

   if(lowerRange > 0.0)
      lowerToMiddlePct = ((priceNow - panelLower) / lowerRange) * 100.0;
   if(upperRange > 0.0)
      middleToUpperPct = ((priceNow - panelMiddle) / upperRange) * 100.0;

   if(lowerToMiddlePct < 0.0) lowerToMiddlePct = 0.0;
   if(lowerToMiddlePct > 100.0) lowerToMiddlePct = 100.0;
   if(middleToUpperPct < 0.0) middleToUpperPct = 0.0;
   if(middleToUpperPct > 100.0) middleToUpperPct = 100.0;

   SetPanelLabel("STATE", 20, 66, "Estado TF:", clrSilver, 9);
   SetPanelLabel("STATETF", 110, 66, "M1:" + m1Bias, m1Color, 9);
   SetPanelLabel("STATETF5", 170, 66, "M5:" + m5Bias, m5Color, 9);
   SetPanelLabel("STATETF15", 230, 66, "M15:" + m15Bias, m15Color, 9);
   SetPanelLabel("SETUP", 20, 84, tradeSetup, clrKhaki, 9);
   SetPanelLabel("TRADING", 20, 102, tradingText, tradingColor, 9);
   SetPanelLabel("MGMT", 20, 120, managementText, managementColor, 9);
   SetPanelLabel("VSTATE", 20, 138, volumeStats, volumeColor, 9);
   SetPanelLabel("VOLLINE", 20, 156, "Vol prom" + IntegerToString(VolumeLookbackBars) + "/actual: " + DoubleToString(avgVolume, 0) + " / " + DoubleToString(currentVolume, 0), clrSilver, 9);
   SetPanelLabel("VOL5", 20, 174, volumeRecent, clrSilver, 9);
   SetPanelLabel("BBSCI", 20, 192, "BB S/C/I: " + DoubleToString(panelUpper, _Digits) + " / " + DoubleToString(panelMiddle, _Digits) + " / " + DoubleToString(panelLower, _Digits), clrSilver, 9);
   SetPanelLabel("TARGETS", 20, 210,
                 DoubleToString(PercentToUpper * 100.0, 0) + "% S / " +
                 DoubleToString(PercentToLower * 100.0, 0) + "% L: " +
                 DoubleToString(targetBuy, _Digits) + " / " +
                 DoubleToString(targetSell, _Digits),
                 clrAqua, 9);
   SetPanelLabel("PCTLOW", 20, 228, "% inferior->media: " + DoubleToString(lowerToMiddlePct, 1) + "%", clrPaleTurquoise, 9);
   SetPanelLabel("PCTUP", 20, 246, "% media->superior: " + DoubleToString(middleToUpperPct, 1) + "%", clrKhaki, 9);
   SetPanelLabel("AVG", 20, 264, "Prom velas " + IntegerToString(AvgCandleLookback) + ": " + DoubleToString(avgCandleSize, _Digits), clrLightGreen, 9);
   SetPanelLabel("LASTA", 20, 282, "Ult alerta:", clrTomato, 9);
   SetPanelLabel("LASTAV", 20, 300, g_lastSimulationAlert, clrWhite, 8);
}

void CleanupPanel()
{
   ObjectsDeleteAll(0, g_panelPrefix);
}

void UpdateClockLabel()
{
   string objName = g_panelPrefix + "CLOCK";
   if(ObjectFind(0, objName) < 0)
      ObjectCreate(0, objName, OBJ_LABEL, 0, 0, 0);

   ObjectSetInteger(0, objName, OBJPROP_CORNER, CORNER_RIGHT_LOWER);
   ObjectSetInteger(0, objName, OBJPROP_XDISTANCE, 18);
   ObjectSetInteger(0, objName, OBJPROP_YDISTANCE, 40);
   ObjectSetInteger(0, objName, OBJPROP_ANCHOR, ANCHOR_RIGHT_LOWER);
   ObjectSetInteger(0, objName, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, objName, OBJPROP_FONTSIZE, 10);
   ObjectSetInteger(0, objName, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, objName, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, objName, OBJPROP_HIDDEN, false);
   ObjectSetString(0, objName, OBJPROP_FONT, "Arial Bold");
   ObjectSetString(0, objName, OBJPROP_TEXT, TimeToString(TimeLocal(), TIME_SECONDS));
}

void UpdateTradePnlLabel()
{
   string objName = g_panelPrefix + "TRADE_PNL";
   double pnl = 0.0;
   bool hasTrade = false;

   if(IsSimulationMode())
   {
      if(g_simBuyOpen)
      {
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         hasTrade = OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, g_runtimeLotSize, g_simBuyEntry, bid, pnl);
      }
      else if(g_simSellOpen)
      {
         double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         hasTrade = OrderCalcProfit(ORDER_TYPE_SELL, _Symbol, g_runtimeLotSize, g_simSellEntry, ask, pnl);
      }
   }
   else
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0)
            continue;

         if(!PositionSelectByTicket(ticket))
            continue;

         if(PositionGetString(POSITION_SYMBOL) != _Symbol)
            continue;

         if((ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
            continue;

         pnl += PositionGetDouble(POSITION_PROFIT);
         hasTrade = true;
      }
   }

   if(!hasTrade)
   {
      ObjectDelete(0, objName);
      return;
   }

   if(ObjectFind(0, objName) < 0)
      ObjectCreate(0, objName, OBJ_LABEL, 0, 0, 0);

   color pnlColor = clrSilver;
   if(pnl > 0.0)
      pnlColor = clrLimeGreen;
   else if(pnl < 0.0)
      pnlColor = clrTomato;

   ObjectSetInteger(0, objName, OBJPROP_CORNER, CORNER_RIGHT_LOWER);
   ObjectSetInteger(0, objName, OBJPROP_XDISTANCE, 18);
   ObjectSetInteger(0, objName, OBJPROP_YDISTANCE, 18);
   ObjectSetInteger(0, objName, OBJPROP_ANCHOR, ANCHOR_RIGHT_LOWER);
   ObjectSetInteger(0, objName, OBJPROP_COLOR, pnlColor);
   ObjectSetInteger(0, objName, OBJPROP_FONTSIZE, 12);
   ObjectSetInteger(0, objName, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, objName, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, objName, OBJPROP_HIDDEN, false);
   ObjectSetString(0, objName, OBJPROP_FONT, "Arial Bold");
   ObjectSetString(0, objName, OBJPROP_TEXT, "P&L " + DoubleToString(pnl, 2) + " USD");
}

double GetActiveTradeTPPrice()
{
   if(IsSimulationMode())
   {
      if(g_simBuyOpen && g_simBuyTP > 0.0)
         return g_simBuyTP;
      if(g_simSellOpen && g_simSellTP > 0.0)
         return g_simSellTP;
      return 0.0;
   }

   ulong ticket = 0;
   if(GetPositionTicketByType(POSITION_TYPE_BUY, ticket) && PositionSelectByTicket(ticket))
      return PositionGetDouble(POSITION_TP);
   if(GetPositionTicketByType(POSITION_TYPE_SELL, ticket) && PositionSelectByTicket(ticket))
      return PositionGetDouble(POSITION_TP);

   return 0.0;
}

bool AdjustOpenTradeTP(const bool increase)
{
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double step = NormalizeDouble(ManualTPAdjustStepPrice, _Digits);
   if(point <= 0.0 || step <= 0.0)
      return false;

   double delta = increase ? step : -step;

   if(IsSimulationMode())
   {
      if(g_simBuyOpen && g_simBuyTP > 0.0)
      {
         g_simBuyTP = NormalizeDouble(MathMax(g_simBuyEntry + point, g_simBuyTP + delta), _Digits);
         NotifySimulation("SIM BUY TP adjust | newTP=" + DoubleToString(g_simBuyTP, _Digits));
         return true;
      }
      if(g_simSellOpen && g_simSellTP > 0.0)
      {
         g_simSellTP = NormalizeDouble(MathMin(g_simSellEntry - point, g_simSellTP + delta), _Digits);
         if(g_simSellTP <= 0.0)
            g_simSellTP = NormalizeDouble(g_simSellEntry - point, _Digits);
         NotifySimulation("SIM SELL TP adjust | newTP=" + DoubleToString(g_simSellTP, _Digits));
         return true;
      }
      return false;
   }

   ulong ticket = 0;
   if(GetPositionTicketByType(POSITION_TYPE_BUY, ticket) && PositionSelectByTicket(ticket))
   {
      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL = PositionGetDouble(POSITION_SL);
      double currentTP = PositionGetDouble(POSITION_TP);
      if(currentTP <= 0.0)
         return false;

      double newTP = NormalizeDouble(MathMax(entry + point, currentTP + delta), _Digits);
      trade.SetDeviationInPoints(SlippagePoints);
      if(trade.PositionModify(ticket, currentSL, newTP))
      {
         Print("BUY TP adjusted manually. NewTP=", newTP);
         return true;
      }
      Print("BUY TP adjust failed. retcode=", trade.ResultRetcode(), " desc=", trade.ResultRetcodeDescription());
      return false;
   }

   if(GetPositionTicketByType(POSITION_TYPE_SELL, ticket) && PositionSelectByTicket(ticket))
   {
      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL = PositionGetDouble(POSITION_SL);
      double currentTP = PositionGetDouble(POSITION_TP);
      if(currentTP <= 0.0)
         return false;

      double newTP = NormalizeDouble(MathMin(entry - point, currentTP + delta), _Digits);
      if(newTP <= 0.0)
         newTP = NormalizeDouble(entry - point, _Digits);
      trade.SetDeviationInPoints(SlippagePoints);
      if(trade.PositionModify(ticket, currentSL, newTP))
      {
         Print("SELL TP adjusted manually. NewTP=", newTP);
         return true;
      }
      Print("SELL TP adjust failed. retcode=", trade.ResultRetcode(), " desc=", trade.ResultRetcodeDescription());
      return false;
   }

   return false;
}

void UpdateTargetMarkers(const double targetSell, const double targetBuy)
{
   datetime barTime = iTime(_Symbol, GetTradingTimeframe(), 0);
   if(barTime == 0)
      return;
   int tfSeconds = PeriodSeconds(GetTradingTimeframe());
   if(tfSeconds <= 0)
      tfSeconds = 60;
   datetime endTime = barTime + (datetime)(tfSeconds);
   datetime labelTime = endTime;
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double labelOffset = (point > 0.0) ? (point * 30.0) : 0.0;

   string sellMarker = g_panelPrefix + "MARKER_10I";
   string buyMarker = g_panelPrefix + "MARKER_90S";
   string sellLabel = g_panelPrefix + "LABEL_10I";
   string buyLabel = g_panelPrefix + "LABEL_90S";
   bool showBuy = HasOpenPosition(POSITION_TYPE_BUY);
   bool showSell = HasOpenPosition(POSITION_TYPE_SELL);
   double buyProfitAtTarget = CalculateTargetProfitLabelValue(POSITION_TYPE_BUY, targetBuy);
   double sellProfitAtTarget = CalculateTargetProfitLabelValue(POSITION_TYPE_SELL, targetSell);

   if(g_isPaused)
   {
      ObjectDelete(0, sellMarker);
      ObjectDelete(0, sellLabel);
      ObjectDelete(0, buyMarker);
      ObjectDelete(0, buyLabel);
      return;
   }

   if(!showSell)
   {
      ObjectDelete(0, sellMarker);
      ObjectDelete(0, sellLabel);
   }

   if(!showBuy)
   {
      ObjectDelete(0, buyMarker);
      ObjectDelete(0, buyLabel);
   }

   if(!showBuy && !showSell)
      return;

   if(showSell && ObjectFind(0, sellMarker) < 0)
      ObjectCreate(0, sellMarker, OBJ_TREND, 0, barTime, targetSell, endTime, targetSell);
   if(showBuy && ObjectFind(0, buyMarker) < 0)
      ObjectCreate(0, buyMarker, OBJ_TREND, 0, barTime, targetBuy, endTime, targetBuy);
   if(showSell && ObjectFind(0, sellLabel) < 0)
      ObjectCreate(0, sellLabel, OBJ_TEXT, 0, labelTime, targetSell);
   if(showBuy && ObjectFind(0, buyLabel) < 0)
      ObjectCreate(0, buyLabel, OBJ_TEXT, 0, labelTime, targetBuy);

   if(showSell)
   {
      ObjectMove(0, sellMarker, 0, barTime, targetSell);
      ObjectMove(0, sellMarker, 1, endTime, targetSell);
      ObjectMove(0, sellLabel, 0, labelTime, targetSell + labelOffset);
   }

   if(showBuy)
   {
      ObjectMove(0, buyMarker, 0, barTime, targetBuy);
      ObjectMove(0, buyMarker, 1, endTime, targetBuy);
      ObjectMove(0, buyLabel, 0, labelTime, targetBuy + labelOffset);
   }

   if(showSell)
   {
      ObjectSetInteger(0, sellMarker, OBJPROP_COLOR, clrAqua);
      ObjectSetInteger(0, sellMarker, OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, sellMarker, OBJPROP_STYLE, STYLE_SOLID);
      ObjectSetInteger(0, sellMarker, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, sellMarker, OBJPROP_BACK, false);
      ObjectSetInteger(0, sellMarker, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, sellMarker, OBJPROP_SELECTED, false);
      ObjectSetInteger(0, sellMarker, OBJPROP_HIDDEN, false);
   }

   if(showBuy)
   {
      ObjectSetInteger(0, buyMarker, OBJPROP_COLOR, clrGold);
      ObjectSetInteger(0, buyMarker, OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, buyMarker, OBJPROP_STYLE, STYLE_SOLID);
      ObjectSetInteger(0, buyMarker, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, buyMarker, OBJPROP_BACK, false);
      ObjectSetInteger(0, buyMarker, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, buyMarker, OBJPROP_SELECTED, false);
      ObjectSetInteger(0, buyMarker, OBJPROP_HIDDEN, false);
   }

   if(showSell)
   {
      ObjectSetInteger(0, sellLabel, OBJPROP_COLOR, clrAqua);
      ObjectSetInteger(0, sellLabel, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, sellLabel, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, sellLabel, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, sellLabel, OBJPROP_SELECTED, false);
      ObjectSetInteger(0, sellLabel, OBJPROP_HIDDEN, false);
      ObjectSetString(0, sellLabel, OBJPROP_TEXT, "$" + DoubleToString(sellProfitAtTarget, 2));
   }

   if(showBuy)
   {
      ObjectSetInteger(0, buyLabel, OBJPROP_COLOR, clrGold);
      ObjectSetInteger(0, buyLabel, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, buyLabel, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, buyLabel, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, buyLabel, OBJPROP_SELECTED, false);
      ObjectSetInteger(0, buyLabel, OBJPROP_HIDDEN, false);
      ObjectSetString(0, buyLabel, OBJPROP_TEXT, "$" + DoubleToString(buyProfitAtTarget, 2));
   }
}

double CalculateTargetProfitLabelValue(const ENUM_POSITION_TYPE type, const double targetPrice)
{
   double profit = 0.0;

   if(IsSimulationMode())
   {
      double entry = 0.0;
      double volume = g_runtimeLotSize;
      ENUM_ORDER_TYPE orderType = (type == POSITION_TYPE_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;

      if(type == POSITION_TYPE_BUY && g_simBuyOpen)
         entry = g_simBuyEntry;
      else if(type == POSITION_TYPE_SELL && g_simSellOpen)
         entry = g_simSellEntry;
      else
         return 0.0;

      if(OrderCalcProfit(orderType, _Symbol, volume, entry, targetPrice, profit))
         return profit;
      return 0.0;
   }

   ulong ticket = 0;
   if(!GetPositionTicketByType(type, ticket) || !PositionSelectByTicket(ticket))
      return 0.0;

   double entry = PositionGetDouble(POSITION_PRICE_OPEN);
   double volume = PositionGetDouble(POSITION_VOLUME);
   ENUM_ORDER_TYPE orderType = (type == POSITION_TYPE_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;

   if(OrderCalcProfit(orderType, _Symbol, volume, entry, targetPrice, profit))
      return profit;

   return 0.0;
}

void SetPanelVisibility(const bool visible)
{
   string names[] = {"STATE","STATETF","STATETF5","STATETF15","SETUP","TRADING","MGMT","VSTATE","ERR","VOLLINE","VOL5","BBSCI","TARGETS","PCTLOW","PCTUP","AVG","LASTA","LASTAV"};
   for(int i = 0; i < ArraySize(names); i++)
   {
      string objName = g_panelPrefix + names[i];
      if(ObjectFind(0, objName) >= 0)
         ObjectSetInteger(0, objName, OBJPROP_TIMEFRAMES, visible ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
   }
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "TOGGLE")
   {
      g_panelMinimized = !g_panelMinimized;
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "PAUSE")
   {
      g_isPaused = !g_isPaused;
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "SIMMODE")
   {
      g_runtimeSimulationMode = !g_runtimeSimulationMode;
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "MANBUY")
   {
      OpenBuy("Manual BUY button");
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "MANSELL")
   {
      OpenSell("Manual SELL button");
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "MANCLOSE")
   {
      if(HasOpenPosition(POSITION_TYPE_BUY))
         CloseBuyPosition("Manual CLOSE button");
      else if(HasOpenPosition(POSITION_TYPE_SELL))
         CloseSellPosition("Manual CLOSE button");
      g_exitAtBEArmed = false;
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "MANCLOSEREV")
   {
      bool reversed = false;
      if(HasOpenPosition(POSITION_TYPE_BUY))
      {
         if(CloseBuyPosition("Manual CLOSE REV button"))
            reversed = OpenSell("Manual SELL reverse button");
      }
      else if(HasOpenPosition(POSITION_TYPE_SELL))
      {
         if(CloseSellPosition("Manual CLOSE REV button"))
            reversed = OpenBuy("Manual BUY reverse button");
      }
      g_exitAtBEArmed = false;
      if(!reversed)
         Print("CLOSE REV did not open reverse position.");
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "EXITBE")
   {
      g_exitAtBEArmed = !g_exitAtBEArmed;
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "TPDOWN")
   {
      g_runtimeManualTPUsd = MathMax(0.0, NormalizeDouble(g_runtimeManualTPUsd - ManualTradeTPStep_USD, 2));
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "TPUP")
   {
      g_runtimeManualTPUsd = NormalizeDouble(g_runtimeManualTPUsd + ManualTradeTPStep_USD, 2);
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "LOTDOWN")
   {
      g_runtimeLotSize = MathMax(0.01, NormalizeDouble(g_runtimeLotSize - 0.01, 2));
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "LOTUP")
   {
      g_runtimeLotSize = NormalizeDouble(g_runtimeLotSize + 0.01, 2);
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "TF1")
   {
      g_runtimeTFMinutes = 1;
      RebuildBandsHandle();
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "TF5")
   {
      g_runtimeTFMinutes = 5;
      RebuildBandsHandle();
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "TF15")
   {
      g_runtimeTFMinutes = 15;
      RebuildBandsHandle();
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "TPPRICEDOWN")
   {
      AdjustOpenTradeTP(false);
      UpdatePanel();
      ChartRedraw(0);
   }
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_panelPrefix + "TPPRICEUP")
   {
      AdjustOpenTradeTP(true);
      UpdatePanel();
      ChartRedraw(0);
   }
}

string DetectMarketState()
{
   double upper[];
   double middle[];
   double lower[];
   double avgCandleSize = CalculateAverageCandleSize();

   if(avgCandleSize <= 0.0)
      return "NEUTRAL";

   if(!ReadBands(1, TrendLookbackBars + 1, upper, middle, lower))
      return "NEUTRAL";

   double middleNow = middle[0];
   double middlePast = middle[TrendLookbackBars];
   double slopeInAvgCandles = MathAbs(middleNow - middlePast) / avgCandleSize;
   double bandWidthInAvgCandles = (upper[0] - lower[0]) / avgCandleSize;

   if(slopeInAvgCandles >= TrendSlopeThreshold)
      return "TENDENCIA";

   if(slopeInAvgCandles < TrendSlopeThreshold && bandWidthInAvgCandles <= RangeWidthThreshold)
      return "RANGO";

   return "NEUTRAL";
}

string GetMarketStateLabel()
{
   double upper[];
   double middle[];
   double lower[];
   double avgCandleSize = CalculateAverageCandleSize();

   if(avgCandleSize <= 0.0)
      return "NEUTRAL";

   if(!ReadBands(1, TrendLookbackBars + 1, upper, middle, lower))
      return "NEUTRAL";

   double middleNow = middle[0];
   double middlePast = middle[TrendLookbackBars];
   double slopeInAvgCandles = MathAbs(middleNow - middlePast) / avgCandleSize;
   double bandWidthInAvgCandles = (upper[0] - lower[0]) / avgCandleSize;
   string marketState = DetectMarketState();

   if(marketState == "RANGO")
      return "RANGO (S/W: " + DoubleToString(slopeInAvgCandles, 2) + "/" + DoubleToString(bandWidthInAvgCandles, 2) + ")";

   return marketState;
}

bool IsTradingBlockedByRange()
{
   if(AllowTradingInRange)
      return false;

   return (DetectMarketState() == "RANGO");
}

bool IsNewBar()
{
   datetime currentBarTime = iTime(_Symbol, GetTradingTimeframe(), 0);
   if(currentBarTime == 0)
      return false;

   if(g_lastBarTime == 0)
   {
      g_lastBarTime = currentBarTime;
      return false;
   }

   if(currentBarTime != g_lastBarTime)
   {
      g_lastBarTime = currentBarTime;
      return true;
   }

   return false;
}

bool ReadBands(const int startShift,
               const int count,
               double &upper[],
               double &middle[],
               double &lower[])
{
   return ReadBandsFromHandle(g_bandsHandle, startShift, count, upper, middle, lower);
}

bool ReadBandsFromHandle(const int handle,
                         const int startShift,
                         const int count,
                         double &upper[],
                         double &middle[],
                         double &lower[])
{
   if(handle == INVALID_HANDLE)
   {
      Print("ReadBands error: invalid Bollinger handle");
      return false;
   }

   int barsCalculated = BarsCalculated(handle);
   if(barsCalculated < startShift + count)
   {
      Print("ReadBands error: insufficient calculated bars. have=", barsCalculated,
            " need=", (startShift + count));
      return false;
   }

   ArraySetAsSeries(upper, true);
   ArraySetAsSeries(middle, true);
   ArraySetAsSeries(lower, true);

   ResetLastError();
   int copiedMiddle = CopyBuffer(handle, 0, startShift, count, middle);
   int copiedUpper  = CopyBuffer(handle, 1, startShift, count, upper);
   int copiedLower  = CopyBuffer(handle, 2, startShift, count, lower);

   if(copiedMiddle != count || copiedUpper != count || copiedLower != count)
   {
      Print("ReadBands error: failed to copy Bollinger buffers. middle=", copiedMiddle,
            " upper=", copiedUpper, " lower=", copiedLower, " error=", GetLastError());
      return false;
   }

   return true;
}

bool ReadBandsWithFallback(const int preferredShift,
                           const int count,
                           double &upper[],
                           double &middle[],
                           double &lower[])
{
   int tempHandle = iBands(_Symbol,
                           GetTradingTimeframe(),
                           BollingerPeriod,
                           BollingerShift,
                           BollingerDeviation,
                           AppliedPrice);
   if(tempHandle != INVALID_HANDLE)
   {
      bool ok = ReadBandsFromHandle(tempHandle, preferredShift, count, upper, middle, lower);
      if(!ok && preferredShift == 0)
         ok = ReadBandsFromHandle(tempHandle, 1, count, upper, middle, lower);
      IndicatorRelease(tempHandle);

      if(ok)
      {
         Print("ReadBands panel: using temporary Bollinger handle");
         return true;
      }
   }

   if(ReadBands(preferredShift, count, upper, middle, lower))
      return true;

   if(preferredShift == 0 && ReadBands(1, count, upper, middle, lower))
   {
      Print("ReadBands fallback: using shift 1 because shift 0 was not available yet");
      return true;
   }

   return false;
}

double GetAppliedPriceValue(const MqlRates &rate)
{
   switch(AppliedPrice)
   {
      case PRICE_OPEN:    return rate.open;
      case PRICE_HIGH:    return rate.high;
      case PRICE_LOW:     return rate.low;
      case PRICE_MEDIAN:  return (rate.high + rate.low) / 2.0;
      case PRICE_TYPICAL: return (rate.high + rate.low + rate.close) / 3.0;
      case PRICE_WEIGHTED:return (rate.high + rate.low + (2.0 * rate.close)) / 4.0;
      case PRICE_CLOSE:
      default:            return rate.close;
   }
}

bool ReadPanelBands(double &upper,
                    double &middle,
                    double &lower)
{
   if(ReadBandsForTimeframe(GetTradingTimeframe(), 0, upper, middle, lower))
      return true;
   return ReadBandsForTimeframe(GetTradingTimeframe(), 1, upper, middle, lower);
}

bool ReadBandsForTimeframe(const ENUM_TIMEFRAMES timeframe,
                           const int startShift,
                           double &upper,
                           double &middle,
                           double &lower)
{
   int totalNeeded = BollingerShift + BollingerPeriod + startShift;
   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   if(CopyRates(_Symbol, timeframe, 0, totalNeeded + 2, rates) < totalNeeded)
      return false;

   int startIndex = BollingerShift + startShift;
   double sum = 0.0;
   for(int i = 0; i < BollingerPeriod; i++)
      sum += GetAppliedPriceValue(rates[startIndex + i]);

   double mean = sum / BollingerPeriod;
   double variance = 0.0;
   for(int i = 0; i < BollingerPeriod; i++)
   {
      double value = GetAppliedPriceValue(rates[startIndex + i]);
      variance += (value - mean) * (value - mean);
   }

   double stdDev = MathSqrt(variance / BollingerPeriod);
   middle = NormalizeDouble(mean, _Digits);
   upper = NormalizeDouble(mean + (BollingerDeviation * stdDev), _Digits);
   lower = NormalizeDouble(mean - (BollingerDeviation * stdDev), _Digits);
   return true;
}

bool DetectBullishCross(const double prevClose,
                        const double currClose,
                        const double prevMiddle,
                        const double currMiddle)
{
   bool crossed = (prevClose <= prevMiddle && currClose > currMiddle);
   if(crossed)
      Print("Bullish cross detected: prevClose=", prevClose, " prevMiddle=", prevMiddle,
            " currClose=", currClose, " currMiddle=", currMiddle);
   return crossed;
}

bool DetectBearishCross(const double prevClose,
                        const double currClose,
                        const double prevMiddle,
                        const double currMiddle)
{
   bool crossed = (prevClose >= prevMiddle && currClose < currMiddle);
   if(crossed)
      Print("Bearish cross detected: prevClose=", prevClose, " prevMiddle=", prevMiddle,
            " currClose=", currClose, " currMiddle=", currMiddle);
   return crossed;
}

double CalculateBuyTarget(const double upperBand, const double middleBand)
{
   double range = upperBand - middleBand;
   double target = upperBand - (1.0 - PercentToUpper) * range;
   if(target > upperBand)
      target = upperBand;
   if(target < middleBand)
      target = middleBand;
   target = NormalizeDouble(target, _Digits);
   Print("Calculated buy target: ", target);
   return target;
}

double CalculateSellTarget(const double lowerBand, const double middleBand)
{
   double range = middleBand - lowerBand;
   double target = middleBand - PercentToLower * range;
   if(target < lowerBand)
      target = lowerBand;
   if(target > middleBand)
      target = middleBand;
   target = NormalizeDouble(target, _Digits);
   Print("Calculated sell target: ", target);
   return target;
}

double CalculateBuyBreakEvenTrigger(const double upperBand, const double middleBand)
{
   double trigger = middleBand + BreakEvenPercentFromMiddle * (upperBand - middleBand);
   return NormalizeDouble(trigger, _Digits);
}

double CalculateSellBreakEvenTrigger(const double lowerBand, const double middleBand)
{
   double trigger = middleBand - BreakEvenPercentFromMiddle * (middleBand - lowerBand);
   return NormalizeDouble(trigger, _Digits);
}

double CalculateBuyProfitLockTrigger(const double upperBand, const double middleBand)
{
   double trigger = middleBand + ProfitLockTriggerPercent * (upperBand - middleBand);
   return NormalizeDouble(trigger, _Digits);
}

double CalculateSellProfitLockTrigger(const double lowerBand, const double middleBand)
{
   double trigger = middleBand - ProfitLockTriggerPercent * (middleBand - lowerBand);
   return NormalizeDouble(trigger, _Digits);
}

double CalculateAverageCandleSize()
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   if(CopyRates(_Symbol, GetTradingTimeframe(), 1, AvgCandleLookback, rates) < AvgCandleLookback)
   {
      Print("Average candle size error: unable to read ", AvgCandleLookback, " bars. Error=", GetLastError());
      return 0.0;
   }

   double totalRange = 0.0;
   for(int i = 0; i < AvgCandleLookback; i++)
      totalRange += (rates[i].high - rates[i].low);

   return NormalizeDouble(totalRange / AvgCandleLookback, _Digits);
}

double CalculateAverageVolume()
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   if(CopyRates(_Symbol, GetTradingTimeframe(), 1, VolumeLookbackBars, rates) < VolumeLookbackBars)
   {
      Print("Average volume error: unable to read ", VolumeLookbackBars, " bars. Error=", GetLastError());
      return 0.0;
   }

   double totalVolume = 0.0;
   for(int i = 0; i < VolumeLookbackBars; i++)
   {
      long volume = (rates[i].real_volume > 0) ? rates[i].real_volume : rates[i].tick_volume;
      totalVolume += (double)volume;
   }

   return totalVolume / VolumeLookbackBars;
}

double GetCurrentBarVolume()
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   if(CopyRates(_Symbol, GetTradingTimeframe(), 0, 1, rates) < 1)
      return 0.0;

   long volume = (rates[0].real_volume > 0) ? rates[0].real_volume : rates[0].tick_volume;
   return (double)volume;
}

string GetVolumeState(double currentVolume, double averageVolume)
{
   if(averageVolume <= 0.0)
      return "N/A";

   double ratio = currentVolume / averageVolume;

   if(ratio >= 1.50)
      return "MUY ALTO";
   if(ratio >= 1.10)
      return "ARRIBA DEL PROMEDIO";
   if(ratio <= 0.50)
      return "MUY BAJO";
   return "DENTRO DEL PROMEDIO";
}

string BuildVolumeStatsLine()
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   if(CopyRates(_Symbol, GetTradingTimeframe(), 0, VolumeLookbackBars + 1, rates) < VolumeLookbackBars + 1)
      return "Vol xProm" + IntegerToString(VolumeLookbackBars) + ": --";

   double totalVolume = 0.0;
   for(int i = 1; i <= VolumeLookbackBars; i++)
   {
      long volume = (rates[i].real_volume > 0) ? rates[i].real_volume : rates[i].tick_volume;
      totalVolume += (double)volume;
   }

   if(totalVolume <= 0.0)
      return "Vol xProm" + IntegerToString(VolumeLookbackBars) + ": --";

   double avgVolume = totalVolume / VolumeLookbackBars;
   long currentRaw = (rates[0].real_volume > 0) ? rates[0].real_volume : rates[0].tick_volume;
   double currentRatio = (double)currentRaw / avgVolume;
   double maxRatio = 0.0;
   int countOver2x = 0;
   int countOver3x = 0;

   for(int i = 1; i <= VolumeLookbackBars; i++)
   {
      long raw = (rates[i].real_volume > 0) ? rates[i].real_volume : rates[i].tick_volume;
      double ratio = (double)raw / avgVolume;
      if(ratio > maxRatio)
         maxRatio = ratio;
      if(ratio >= 2.0)
         countOver2x++;
      if(ratio >= 3.0)
         countOver3x++;
   }

   return "Vol xProm" + IntegerToString(VolumeLookbackBars) +
          ": [act " + DoubleToString(currentRatio, 1) +
          "x] [max " + DoubleToString(maxRatio, 1) +
          "x] [>2x " + IntegerToString(countOver2x) +
          "] [>3x " + IntegerToString(countOver3x) + "]";
}

string BuildRecentVolumeLine()
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   if(CopyRates(_Symbol, GetTradingTimeframe(), 0, VolumeLookbackBars + 5, rates) < VolumeLookbackBars + 5)
      return "Vol5: --";

   double totalVolume = 0.0;
   for(int i = 5; i < VolumeLookbackBars + 5; i++)
   {
      long volume = (rates[i].real_volume > 0) ? rates[i].real_volume : rates[i].tick_volume;
      totalVolume += (double)volume;
   }

   if(totalVolume <= 0.0)
      return "Vol5: --";

   double avgVolume = totalVolume / VolumeLookbackBars;
   double ratios[5];
   string parts = "";
   double ratioSum = 0.0;

   for(int i = 0; i < 5; i++)
   {
      long raw = (rates[5 - i].real_volume > 0) ? rates[5 - i].real_volume : rates[5 - i].tick_volume;
      ratios[i] = (double)raw / avgVolume;
      ratioSum += ratios[i];
      if(i > 0)
         parts += " ";
      parts += DoubleToString(ratios[i], 1) + "x";
   }

   string trend = "estable";
   if(ratios[4] > ratios[0] * 1.20)
      trend = "subiendo";
   else if(ratios[4] < ratios[0] * 0.80)
      trend = "bajando";

   double avgRecentRatio = ratioSum / 5.0;
   if(avgRecentRatio <= 0.6)
      trend = "bajo";
   else if(avgRecentRatio >= 1.5)
      trend = "ALTO";

   return "Vol5: [" + parts + "] [" + trend + "]";
}

bool HasOpenPosition(const ENUM_POSITION_TYPE type)
{
   if(IsSimulationMode())
   {
      if(type == POSITION_TYPE_BUY)
         return g_simBuyOpen;
      if(type == POSITION_TYPE_SELL)
         return g_simSellOpen;
      return false;
   }

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;

      if(!PositionSelectByTicket(ticket))
         continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      if((ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == type)
         return true;
   }

   return false;
}

bool HasAnyOpenPosition()
{
   if(IsSimulationMode())
      return (g_simBuyOpen || g_simSellOpen);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;

      if(!PositionSelectByTicket(ticket))
         continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      if((ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      return true;
   }

   return false;
}

bool GetPositionTicketByType(const ENUM_POSITION_TYPE type, ulong &ticket)
{
   ticket = 0;

    if(IsSimulationMode())
   {
      if(type == POSITION_TYPE_BUY && g_simBuyOpen)
      {
         ticket = 1;
         return true;
      }

      if(type == POSITION_TYPE_SELL && g_simSellOpen)
      {
         ticket = 2;
         return true;
      }

      return false;
   }

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong currentTicket = PositionGetTicket(i);
      if(currentTicket == 0)
         continue;

      if(!PositionSelectByTicket(currentTicket))
         continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      if((ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == type)
      {
         ticket = currentTicket;
         return true;
      }
   }

   return false;
}

bool OpenBuy(const string reason)
{
   if(HasOpenPosition(POSITION_TYPE_BUY))
   {
      Print("Skipping BUY: a BUY position is already open");
      return false;
   }

   if(OnePositionAtATime && HasAnyOpenPosition())
   {
      Print("Skipping BUY: OnePositionAtATime is enabled and a position already exists");
      return false;
   }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(ask <= 0.0)
   {
      Print("OpenBuy error: invalid ask price");
      return false;
   }

   double buyEntryPrice = ask;

   if(buyEntryPrice <= 0.0)
   {
      Print("OpenBuy error: invalid target buy entry price=", buyEntryPrice);
      return false;
   }

   if(IsSimulationMode())
   {
      g_simBuyOpen = true;
      g_simBuyEntry = buyEntryPrice;
      g_simBuySL = UseStopLoss ? NormalizeDouble(buyEntryPrice - StopLossPoints * SymbolInfoDouble(_Symbol, SYMBOL_POINT), _Digits) : 0.0;
      g_simBuyTP = (reason == "Manual BUY button" && g_runtimeManualTPUsd > 0.0)
                   ? CalculateProfitTargetPrice(ORDER_TYPE_BUY, buyEntryPrice, g_runtimeLotSize, g_runtimeManualTPUsd)
                   : 0.0;
      g_buyDisableBandTarget = (reason == "Manual BUY button" && g_isPaused);
      g_buyManualMoveToBE = (reason == "Manual BUY button");
      g_buyTrailActive = false;
      g_buyProfitLockDone = false;
      NotifySimulation("SIM BUY open | reason=" + reason + " | price=" + DoubleToString(buyEntryPrice, _Digits));
      return true;
   }

   double sl = 0.0;
   double tp = 0.0;
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);

   if(UseStopLoss)
      sl = NormalizeDouble(buyEntryPrice - StopLossPoints * point, _Digits);
   if(reason == "Manual BUY button" && g_runtimeManualTPUsd > 0.0)
      tp = CalculateProfitTargetPrice(ORDER_TYPE_BUY, buyEntryPrice, g_runtimeLotSize, g_runtimeManualTPUsd);
   else if(UseTakeProfit)
      tp = NormalizeDouble(buyEntryPrice + TakeProfitPoints * point, _Digits);

   trade.SetDeviationInPoints(SlippagePoints);
   bool ok = (reason == "Manual BUY button")
             ? trade.Buy(g_runtimeLotSize, _Symbol, 0.0, sl, tp, reason)
             : trade.Buy(g_runtimeLotSize, _Symbol, 0.0, sl, tp, reason);
   if(ok)
   {
      g_buyDisableBandTarget = (reason == "Manual BUY button" && g_isPaused);
      g_buyManualMoveToBE = (reason == "Manual BUY button");
      g_buyTrailActive = false;
      g_buyProfitLockDone = false;
      Print("BUY opened. Reason=", reason, " price=", buyEntryPrice, " sl=", sl, " tp=", tp);
   }
   else
      Print("BUY open failed. Reason=", reason, " retcode=", trade.ResultRetcode(),
            " desc=", trade.ResultRetcodeDescription());

   return ok;
}

double CalculateAverageCandleSizeForTimeframe(const ENUM_TIMEFRAMES timeframe)
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   if(CopyRates(_Symbol, timeframe, 1, AvgCandleLookback, rates) < AvgCandleLookback)
      return 0.0;

   double total = 0.0;
   for(int i = 0; i < AvgCandleLookback; i++)
      total += (rates[i].high - rates[i].low);

   return total / AvgCandleLookback;
}

string GetTimeframeBias(const ENUM_TIMEFRAMES timeframe)
{
   double avgCandleSize = CalculateAverageCandleSizeForTimeframe(timeframe);
   if(avgCandleSize <= 0.0)
      return "R";

   double upperNow = 0.0;
   double middleNow = 0.0;
   double lowerNow = 0.0;
   double upperPast = 0.0;
   double middlePast = 0.0;
   double lowerPast = 0.0;

   if(!ReadBandsForTimeframe(timeframe, 1, upperNow, middleNow, lowerNow) ||
      !ReadBandsForTimeframe(timeframe, 1 + TrendLookbackBars, upperPast, middlePast, lowerPast))
      return "R";

   double slopeSigned = (middleNow - middlePast) / avgCandleSize;
   double slopeAbs = MathAbs(slopeSigned);
   double bandWidthInAvgCandles = (upperNow - lowerNow) / avgCandleSize;

   if(slopeAbs < TrendSlopeThreshold && bandWidthInAvgCandles <= RangeWidthThreshold)
      return "R";

   if(slopeSigned > 0.0)
      return "A";
   if(slopeSigned < 0.0)
      return "B";

   return "R";
}

bool ReadRSIValue(const ENUM_TIMEFRAMES timeframe, const int shift, double &value)
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   if(CopyRates(_Symbol, timeframe, shift, RSIPeriod + 1, rates) < RSIPeriod + 1)
      return false;

   double gainSum = 0.0;
   double lossSum = 0.0;
   for(int i = RSIPeriod; i >= 1; i--)
   {
      double previous = GetAppliedPriceValue(rates[i]);
      double current = GetAppliedPriceValue(rates[i - 1]);
      double delta = current - previous;
      if(delta > 0.0)
         gainSum += delta;
      else
         lossSum -= delta;
   }

   if(lossSum == 0.0)
   {
      value = 100.0;
      return true;
   }

   double avgGain = gainSum / RSIPeriod;
   double avgLoss = lossSum / RSIPeriod;
   if(avgLoss == 0.0)
   {
      value = 100.0;
      return true;
   }

   double rs = avgGain / avgLoss;
   value = 100.0 - (100.0 / (1.0 + rs));
   return true;
}

bool ReadMACDValues(const ENUM_TIMEFRAMES timeframe, const int shift, double &mainValue, double &signalValue)
{
   int warmupBars = MathMax(MACDSlowEMA * 3, MACDSignalSMA + MACDSlowEMA + 20);
   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   if(CopyRates(_Symbol, timeframe, shift, warmupBars, rates) < warmupBars)
      return false;

   double alphaFast = 2.0 / (MACDFastEMA + 1.0);
   double alphaSlow = 2.0 / (MACDSlowEMA + 1.0);
   double emaFast = GetAppliedPriceValue(rates[warmupBars - 1]);
   double emaSlow = emaFast;
   double macdValues[];
   ArrayResize(macdValues, warmupBars);
   int macdCount = 0;

   for(int i = warmupBars - 1; i >= 0; i--)
   {
      double price = GetAppliedPriceValue(rates[i]);
      emaFast = alphaFast * price + (1.0 - alphaFast) * emaFast;
      emaSlow = alphaSlow * price + (1.0 - alphaSlow) * emaSlow;
      macdValues[macdCount++] = emaFast - emaSlow;
   }

   if(macdCount < MACDSignalSMA)
      return false;

   mainValue = macdValues[macdCount - 1];
   signalValue = 0.0;
   for(int i = macdCount - MACDSignalSMA; i < macdCount; i++)
      signalValue += macdValues[i];
   signalValue /= MACDSignalSMA;
   return true;
}

int GetSignalScoreThresholdForTimeframe(const ENUM_TIMEFRAMES timeframe)
{
   if(timeframe == PERIOD_M1)
      return SignalScoreThreshold_M1;
   if(timeframe == PERIOD_M5)
      return SignalScoreThreshold_M5;
   if(timeframe == PERIOD_M15)
      return SignalScoreThreshold_M15;
   return SignalScoreThreshold_M5;
}

string BuildTradeSetupLineForTimeframe(const ENUM_TIMEFRAMES timeframe)
{
   double upperCurrent = 0.0;
   double middleCurrent = 0.0;
   double lowerCurrent = 0.0;
   double upperPrevious = 0.0;
   double middlePrevious = 0.0;
   double lowerPrevious = 0.0;
   if(!ReadBandsForTimeframe(timeframe, 1, upperCurrent, middleCurrent, lowerCurrent) ||
      !ReadBandsForTimeframe(timeframe, 2, upperPrevious, middlePrevious, lowerPrevious))
      return "NO 0";

   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   if(CopyRates(_Symbol, timeframe, 1, VolumeLookbackBars + 2, rates) < VolumeLookbackBars + 2)
      return "NO 0";

   double closeCurrent = rates[0].close;
   double closePrevious = rates[1].close;
   double avgVolume = 0.0;
   double currentVolume = 0.0;
   for(int i = 1; i <= VolumeLookbackBars; i++)
   {
      long v = (rates[i].real_volume > 0) ? rates[i].real_volume : rates[i].tick_volume;
      avgVolume += (double)v;
   }
   avgVolume /= VolumeLookbackBars;
   currentVolume = (double)((rates[0].real_volume > 0) ? rates[0].real_volume : rates[0].tick_volume);

   double currentVolumeRatio = (avgVolume > 0.0) ? (currentVolume / avgVolume) : 0.0;
   double buyTarget = CalculateBuyTarget(upperCurrent, middleCurrent);
   double sellTarget = CalculateSellTarget(lowerCurrent, middleCurrent);
   double upperSpace = upperCurrent - middleCurrent;
   double lowerSpace = middleCurrent - lowerCurrent;
   bool bullishCross = DetectBullishCross(closePrevious, closeCurrent, middlePrevious, middleCurrent);
   bool bearishCross = DetectBearishCross(closePrevious, closeCurrent, middlePrevious, middleCurrent);
   string m5Bias = GetTimeframeBias(PERIOD_M5);
   string m15Bias = GetTimeframeBias(PERIOD_M15);
   double rsi = 50.0;
   double macdMain = 0.0;
   double macdSignal = 0.0;
   bool hasRsi = ReadRSIValue(timeframe, 1, rsi);
   bool hasMacd = ReadMACDValues(timeframe, 1, macdMain, macdSignal);

   int buyScore = 0;
   int sellScore = 0;

   if(bullishCross) buyScore += 2;
   if(bearishCross) sellScore += 2;
   if(m5Bias == "A") buyScore += 2;
   if(m5Bias == "B") sellScore += 2;
   if(m15Bias == "A") buyScore += 2;
   if(m15Bias == "B") sellScore += 2;
   if(hasMacd && macdMain > macdSignal) buyScore += 2;
   if(hasMacd && macdMain < macdSignal) sellScore += 2;
   if(hasRsi && rsi >= 50.0 && rsi <= 70.0) buyScore += 1;
   if(hasRsi && rsi <= 50.0 && rsi >= 30.0) sellScore += 1;
   if(currentVolumeRatio >= 1.2)
   {
      buyScore += 2;
      sellScore += 2;
   }
   if(upperSpace > 0.0 && (buyTarget - closeCurrent) >= (0.25 * upperSpace)) buyScore += 2;
   if(lowerSpace > 0.0 && (closeCurrent - sellTarget) >= (0.25 * lowerSpace)) sellScore += 2;

   int threshold = GetSignalScoreThresholdForTimeframe(timeframe);
   if(buyScore >= threshold && buyScore >= sellScore + 2)
      return "BUY " + IntegerToString(buyScore);
   if(sellScore >= threshold && sellScore >= buyScore + 2)
      return "SELL " + IntegerToString(sellScore);
   return "NO " + IntegerToString(MathMax(buyScore, sellScore));
}

string BuildTradeSetupLine()
{
   string m1 = BuildTradeSetupLineForTimeframe(PERIOD_M1);
   string m5 = BuildTradeSetupLineForTimeframe(PERIOD_M5);
   string m15 = BuildTradeSetupLineForTimeframe(PERIOD_M15);
   return "Setup TFs: M1 " + m1 + " | M5 " + m5 + " | M15 " + m15;
}

double CalculateProfitTargetPrice(const ENUM_ORDER_TYPE orderType,
                                  const double entryPrice,
                                  const double volume,
                                  const double targetProfit)
{
   if(entryPrice <= 0.0 || volume <= 0.0 || targetProfit <= 0.0)
      return 0.0;

   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(point <= 0.0)
      return 0.0;

   double low = entryPrice;
   double high = entryPrice;
   double profit = 0.0;

   for(int i = 0; i < 200; i++)
   {
      high += (orderType == ORDER_TYPE_BUY ? point : -point);
      if(!OrderCalcProfit(orderType, _Symbol, volume, entryPrice, high, profit))
         return 0.0;
      if(profit >= targetProfit)
         break;
   }

   if(profit < targetProfit)
      return 0.0;

   for(int i = 0; i < 30; i++)
   {
      double mid = NormalizeDouble((low + high) / 2.0, _Digits);
      if(!OrderCalcProfit(orderType, _Symbol, volume, entryPrice, mid, profit))
         return 0.0;

      if(profit >= targetProfit)
         high = mid;
      else
         low = mid;
   }

   return NormalizeDouble(high, _Digits);
}

double CalculateProfitLevelPrice(const ENUM_ORDER_TYPE orderType,
                                 const double entryPrice,
                                 const double volume,
                                 const double targetProfit)
{
   if(entryPrice <= 0.0 || volume <= 0.0)
      return 0.0;

   if(targetProfit > 0.0)
      return CalculateProfitTargetPrice(orderType, entryPrice, volume, targetProfit);

   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(point <= 0.0)
      return 0.0;

   double low = entryPrice;
   double high = entryPrice;
   double profit = 0.0;

   for(int i = 0; i < 200; i++)
   {
      high += (orderType == ORDER_TYPE_BUY ? -point : point);
      if(!OrderCalcProfit(orderType, _Symbol, volume, entryPrice, high, profit))
         return 0.0;
      if(profit <= targetProfit)
         break;
   }

   if(profit > targetProfit)
      return 0.0;

   for(int i = 0; i < 30; i++)
   {
      double mid = NormalizeDouble((low + high) / 2.0, _Digits);
      if(!OrderCalcProfit(orderType, _Symbol, volume, entryPrice, mid, profit))
         return 0.0;

      if(profit <= targetProfit)
         high = mid;
      else
         low = mid;
   }

   return NormalizeDouble(high, _Digits);
}

bool OpenSell(const string reason)
{
   if(HasOpenPosition(POSITION_TYPE_SELL))
   {
      Print("Skipping SELL: a SELL position is already open");
      return false;
   }

   if(OnePositionAtATime && HasAnyOpenPosition())
   {
      Print("Skipping SELL: OnePositionAtATime is enabled and a position already exists");
      return false;
   }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid <= 0.0)
   {
      Print("OpenSell error: invalid bid price");
      return false;
   }

   if(IsSimulationMode())
   {
      g_simSellOpen = true;
      g_simSellEntry = bid;
      g_simSellSL = UseStopLoss ? NormalizeDouble(bid + StopLossPoints * SymbolInfoDouble(_Symbol, SYMBOL_POINT), _Digits) : 0.0;
      g_simSellTP = (reason == "Manual SELL button" && g_runtimeManualTPUsd > 0.0)
                    ? CalculateProfitTargetPrice(ORDER_TYPE_SELL, bid, g_runtimeLotSize, g_runtimeManualTPUsd)
                    : 0.0;
      g_sellDisableBandTarget = (reason == "Manual SELL button" && g_isPaused);
      g_sellManualMoveToBE = (reason == "Manual SELL button");
      g_sellTrailActive = false;
      g_sellProfitLockDone = false;
      NotifySimulation("SIM SELL open | reason=" + reason + " | price=" + DoubleToString(bid, _Digits));
      return true;
   }

   double sl = 0.0;
   double tp = 0.0;
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);

   if(UseStopLoss)
      sl = NormalizeDouble(bid + StopLossPoints * point, _Digits);
   if(reason == "Manual SELL button" && g_runtimeManualTPUsd > 0.0)
      tp = CalculateProfitTargetPrice(ORDER_TYPE_SELL, bid, g_runtimeLotSize, g_runtimeManualTPUsd);
   else if(UseTakeProfit)
      tp = NormalizeDouble(bid - TakeProfitPoints * point, _Digits);

   trade.SetDeviationInPoints(SlippagePoints);
   bool ok = trade.Sell(g_runtimeLotSize, _Symbol, 0.0, sl, tp, reason);
   if(ok)
   {
      g_sellDisableBandTarget = (reason == "Manual SELL button" && g_isPaused);
      g_sellManualMoveToBE = (reason == "Manual SELL button");
      g_sellTrailActive = false;
      g_sellProfitLockDone = false;
      Print("SELL opened. Reason=", reason, " price=", bid, " sl=", sl, " tp=", tp);
   }
   else
      Print("SELL open failed. Reason=", reason, " retcode=", trade.ResultRetcode(),
            " desc=", trade.ResultRetcodeDescription());

   return ok;
}

bool ClosePositionByTicket(const ulong ticket, const string reason)
{
   if(ticket == 0 || !PositionSelectByTicket(ticket))
      return false;

   trade.SetDeviationInPoints(SlippagePoints);
   bool ok = trade.PositionClose(ticket);
   if(ok)
      Print("Position closed. Ticket=", ticket, " reason=", reason);
   else
      Print("Position close failed. Ticket=", ticket, " reason=", reason,
            " retcode=", trade.ResultRetcode(), " desc=", trade.ResultRetcodeDescription());

   return ok;
}

void NotifySimulation(const string message)
{
   g_lastSimulationAlert = message;
   Print(message);
   if(SendSimulationAlerts && PlaySimulationSound)
      PlaySound("alert.wav");
}

bool CloseBuyPosition(const string reason)
{
   if(IsSimulationMode())
   {
      if(!g_simBuyOpen)
         return false;

      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double pnl = bid - g_simBuyEntry;
      NotifySimulation("SIM BUY close | reason=" + reason + " | exit=" + DoubleToString(bid, _Digits) +
                       " | entry=" + DoubleToString(g_simBuyEntry, _Digits) +
                       " | raw_move=" + DoubleToString(pnl, _Digits));
      g_simBuyOpen = false;
      g_simBuyEntry = 0.0;
      g_simBuySL = 0.0;
      g_simBuyTP = 0.0;
      g_buyDisableBandTarget = false;
      g_buyManualMoveToBE = false;
      g_buyTrailActive = false;
      g_buyProfitLockDone = false;
      return true;
   }

   ulong ticket = 0;
   if(!GetPositionTicketByType(POSITION_TYPE_BUY, ticket))
      return false;
   return ClosePositionByTicket(ticket, reason);
}

bool CloseSellPosition(const string reason)
{
   if(IsSimulationMode())
   {
      if(!g_simSellOpen)
         return false;

      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double pnl = g_simSellEntry - ask;
      NotifySimulation("SIM SELL close | reason=" + reason + " | exit=" + DoubleToString(ask, _Digits) +
                       " | entry=" + DoubleToString(g_simSellEntry, _Digits) +
                       " | raw_move=" + DoubleToString(pnl, _Digits));
      g_simSellOpen = false;
      g_simSellEntry = 0.0;
      g_simSellSL = 0.0;
      g_simSellTP = 0.0;
      g_sellDisableBandTarget = false;
      g_sellManualMoveToBE = false;
      g_sellTrailActive = false;
      g_sellProfitLockDone = false;
      return true;
   }

   ulong ticket = 0;
   if(!GetPositionTicketByType(POSITION_TYPE_SELL, ticket))
      return false;
   return ClosePositionByTicket(ticket, reason);
}

void ManageManualBreakEvenAtZero()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   const double triggerRatio = 0.80;
   const double lockRatio = 0.50;

   if(g_buyManualMoveToBE && HasOpenPosition(POSITION_TYPE_BUY))
   {
      if(IsSimulationMode())
      {
         if(g_simBuyOpen && g_simBuyTP > 0.0)
         {
            double tpProfit = 0.0;
            double currentProfit = 0.0;
            if(OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, g_runtimeLotSize, g_simBuyEntry, g_simBuyTP, tpProfit) &&
               OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, g_runtimeLotSize, g_simBuyEntry, bid, currentProfit))
            {
               double triggerProfit = tpProfit * triggerRatio;
               if(currentProfit >= triggerProfit)
               {
                  double newSL = CalculateProfitLevelPrice(ORDER_TYPE_BUY, g_simBuyEntry, g_runtimeLotSize, tpProfit * lockRatio);
                  if(newSL > 0.0)
                  {
                     g_simBuySL = newSL;
                     g_buyManualMoveToBE = false;
                     NotifySimulation("SIM BUY move SL to 50% TP at 80% TP | newSL=" + DoubleToString(g_simBuySL, _Digits));
                  }
               }
            }
         }
      }
      else
      {
         ulong ticket = 0;
         if(GetPositionTicketByType(POSITION_TYPE_BUY, ticket) && PositionSelectByTicket(ticket))
         {
            double entry = PositionGetDouble(POSITION_PRICE_OPEN);
            double volume = PositionGetDouble(POSITION_VOLUME);
            double currentSL = PositionGetDouble(POSITION_SL);
            double currentTP = PositionGetDouble(POSITION_TP);
            if(currentTP > 0.0)
            {
               double tpProfit = 0.0;
               double currentProfit = PositionGetDouble(POSITION_PROFIT);
               if(OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, volume, entry, currentTP, tpProfit))
               {
                  double triggerProfit = tpProfit * triggerRatio;
                  double newSL = CalculateProfitLevelPrice(ORDER_TYPE_BUY, entry, volume, tpProfit * lockRatio);
                  if(currentProfit >= triggerProfit && newSL > 0.0 && (currentSL == 0.0 || currentSL < newSL))
                  {
                     trade.SetDeviationInPoints(SlippagePoints);
                     if(trade.PositionModify(ticket, newSL, currentTP))
                     {
                        g_buyManualMoveToBE = false;
                        Print("BUY manual move SL to 50% TP at 80% TP. NewSL=", newSL);
                     }
                  }
               }
            }
         }
      }
   }

   if(g_sellManualMoveToBE && HasOpenPosition(POSITION_TYPE_SELL))
   {
      if(IsSimulationMode())
      {
         if(g_simSellOpen && g_simSellTP > 0.0)
         {
            double tpProfit = 0.0;
            double currentProfit = 0.0;
            if(OrderCalcProfit(ORDER_TYPE_SELL, _Symbol, g_runtimeLotSize, g_simSellEntry, g_simSellTP, tpProfit) &&
               OrderCalcProfit(ORDER_TYPE_SELL, _Symbol, g_runtimeLotSize, g_simSellEntry, ask, currentProfit))
            {
               double triggerProfit = tpProfit * triggerRatio;
               if(currentProfit >= triggerProfit)
               {
                  double newSL = CalculateProfitLevelPrice(ORDER_TYPE_SELL, g_simSellEntry, g_runtimeLotSize, tpProfit * lockRatio);
                  if(newSL > 0.0)
                  {
                     g_simSellSL = newSL;
                     g_sellManualMoveToBE = false;
                     NotifySimulation("SIM SELL move SL to 50% TP at 80% TP | newSL=" + DoubleToString(g_simSellSL, _Digits));
                  }
               }
            }
         }
      }
      else
      {
         ulong ticket = 0;
         if(GetPositionTicketByType(POSITION_TYPE_SELL, ticket) && PositionSelectByTicket(ticket))
         {
            double entry = PositionGetDouble(POSITION_PRICE_OPEN);
            double volume = PositionGetDouble(POSITION_VOLUME);
            double currentSL = PositionGetDouble(POSITION_SL);
            double currentTP = PositionGetDouble(POSITION_TP);
            if(currentTP > 0.0)
            {
               double tpProfit = 0.0;
               double currentProfit = PositionGetDouble(POSITION_PROFIT);
               if(OrderCalcProfit(ORDER_TYPE_SELL, _Symbol, volume, entry, currentTP, tpProfit))
               {
                  double triggerProfit = tpProfit * triggerRatio;
                  double newSL = CalculateProfitLevelPrice(ORDER_TYPE_SELL, entry, volume, tpProfit * lockRatio);
                  if(currentProfit >= triggerProfit && newSL > 0.0 && (currentSL == 0.0 || currentSL > newSL))
                  {
                     trade.SetDeviationInPoints(SlippagePoints);
                     if(trade.PositionModify(ticket, newSL, currentTP))
                     {
                        g_sellManualMoveToBE = false;
                        Print("SELL manual move SL to 50% TP at 80% TP. NewSL=", newSL);
                     }
                  }
               }
            }
         }
      }
   }
}

void ManageBreakEven(const double upperBand, const double middleBand, const double lowerBand)
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double buyBETrigger = CalculateBuyBreakEvenTrigger(upperBand, middleBand);
   double sellBETrigger = CalculateSellBreakEvenTrigger(lowerBand, middleBand);
   double avgCandleSize = CalculateAverageCandleSize();

   if(avgCandleSize <= 0.0)
      return;

   if(HasOpenPosition(POSITION_TYPE_BUY) && bid >= buyBETrigger)
   {
      if(IsSimulationMode())
      {
         if(g_simBuyOpen && !g_buyTrailActive)
         {
            g_simBuySL = NormalizeDouble(bid - (2.0 * avgCandleSize), _Digits);
            g_buyTrailActive = true;
            NotifySimulation("SIM BUY activate trailing | trigger=" + DoubleToString(buyBETrigger, _Digits) +
                             " | avgCandle=" + DoubleToString(avgCandleSize, _Digits) +
                             " | newSL=" + DoubleToString(g_simBuySL, _Digits));
         }
      }
      else
      {
         ulong ticket = 0;
         if(GetPositionTicketByType(POSITION_TYPE_BUY, ticket) && PositionSelectByTicket(ticket))
         {
            double currentSL = PositionGetDouble(POSITION_SL);
            double currentTP = PositionGetDouble(POSITION_TP);
            if(!g_buyTrailActive)
            {
               double newSL = NormalizeDouble(bid - (2.0 * avgCandleSize), _Digits);
               trade.SetDeviationInPoints(SlippagePoints);
               if(trade.PositionModify(ticket, newSL, currentTP))
               {
                  g_buyTrailActive = true;
                  Print("BUY trailing activated. Trigger=", buyBETrigger, " avgCandle=", avgCandleSize, " newSL=", newSL);
               }
               else
                  Print("BUY trailing activation failed. retcode=", trade.ResultRetcode(),
                        " desc=", trade.ResultRetcodeDescription());
            }
         }
      }
   }

   if(HasOpenPosition(POSITION_TYPE_SELL) && ask <= sellBETrigger)
   {
      if(IsSimulationMode())
      {
         if(g_simSellOpen && !g_sellTrailActive)
         {
            g_simSellSL = NormalizeDouble(ask + (2.0 * avgCandleSize), _Digits);
            g_sellTrailActive = true;
            NotifySimulation("SIM SELL activate trailing | trigger=" + DoubleToString(sellBETrigger, _Digits) +
                             " | avgCandle=" + DoubleToString(avgCandleSize, _Digits) +
                             " | newSL=" + DoubleToString(g_simSellSL, _Digits));
         }
      }
      else
      {
         ulong ticket = 0;
         if(GetPositionTicketByType(POSITION_TYPE_SELL, ticket) && PositionSelectByTicket(ticket))
         {
            double currentTP = PositionGetDouble(POSITION_TP);
            if(!g_sellTrailActive)
            {
               double newSL = NormalizeDouble(ask + (2.0 * avgCandleSize), _Digits);
               trade.SetDeviationInPoints(SlippagePoints);
               if(trade.PositionModify(ticket, newSL, currentTP))
               {
                  g_sellTrailActive = true;
                  Print("SELL trailing activated. Trigger=", sellBETrigger, " avgCandle=", avgCandleSize, " newSL=", newSL);
               }
               else
                  Print("SELL trailing activation failed. retcode=", trade.ResultRetcode(),
                        " desc=", trade.ResultRetcodeDescription());
            }
         }
      }
   }
}

void ManageProfitLock(const double upperBand, const double middleBand, const double lowerBand)
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double buyLockTrigger = CalculateBuyProfitLockTrigger(upperBand, middleBand);
   double sellLockTrigger = CalculateSellProfitLockTrigger(lowerBand, middleBand);
   double buyLockDistance = ProfitLockPercentFromCenter * (upperBand - middleBand);
   double sellLockDistance = ProfitLockPercentFromCenter * (middleBand - lowerBand);

   if(HasOpenPosition(POSITION_TYPE_BUY) && bid >= buyLockTrigger)
   {
      if(IsSimulationMode())
      {
         if(g_simBuyOpen && !g_buyProfitLockDone)
         {
            double newSL = NormalizeDouble(g_simBuyEntry + buyLockDistance, _Digits);
            if(newSL > g_simBuySL)
               g_simBuySL = newSL;
            g_buyProfitLockDone = true;
            NotifySimulation("SIM BUY profit lock | trigger=" + DoubleToString(buyLockTrigger, _Digits) +
                             " | newSL=" + DoubleToString(g_simBuySL, _Digits));
         }
      }
      else
      {
         ulong ticket = 0;
         if(GetPositionTicketByType(POSITION_TYPE_BUY, ticket) && PositionSelectByTicket(ticket) && !g_buyProfitLockDone)
         {
            double entry = PositionGetDouble(POSITION_PRICE_OPEN);
            double currentSL = PositionGetDouble(POSITION_SL);
            double currentTP = PositionGetDouble(POSITION_TP);
            double newSL = NormalizeDouble(entry + buyLockDistance, _Digits);
            if(newSL > currentSL)
            {
               trade.SetDeviationInPoints(SlippagePoints);
               if(trade.PositionModify(ticket, newSL, currentTP))
               {
                  g_buyProfitLockDone = true;
                  Print("BUY profit lock applied. Trigger=", buyLockTrigger, " newSL=", newSL);
               }
               else
                  Print("BUY profit lock failed. retcode=", trade.ResultRetcode(),
                        " desc=", trade.ResultRetcodeDescription());
            }
            else
               g_buyProfitLockDone = true;
         }
      }
   }

   if(HasOpenPosition(POSITION_TYPE_SELL) && ask <= sellLockTrigger)
   {
      if(IsSimulationMode())
      {
         if(g_simSellOpen && !g_sellProfitLockDone)
         {
            double newSL = NormalizeDouble(g_simSellEntry - sellLockDistance, _Digits);
            if(g_simSellSL == 0.0 || newSL < g_simSellSL)
               g_simSellSL = newSL;
            g_sellProfitLockDone = true;
            NotifySimulation("SIM SELL profit lock | trigger=" + DoubleToString(sellLockTrigger, _Digits) +
                             " | newSL=" + DoubleToString(g_simSellSL, _Digits));
         }
      }
      else
      {
         ulong ticket = 0;
         if(GetPositionTicketByType(POSITION_TYPE_SELL, ticket) && PositionSelectByTicket(ticket) && !g_sellProfitLockDone)
         {
            double entry = PositionGetDouble(POSITION_PRICE_OPEN);
            double currentSL = PositionGetDouble(POSITION_SL);
            double currentTP = PositionGetDouble(POSITION_TP);
            double newSL = NormalizeDouble(entry - sellLockDistance, _Digits);
            if(currentSL == 0.0 || newSL < currentSL)
            {
               trade.SetDeviationInPoints(SlippagePoints);
               if(trade.PositionModify(ticket, newSL, currentTP))
               {
                  g_sellProfitLockDone = true;
                  Print("SELL profit lock applied. Trigger=", sellLockTrigger, " newSL=", newSL);
               }
               else
                  Print("SELL profit lock failed. retcode=", trade.ResultRetcode(),
                        " desc=", trade.ResultRetcodeDescription());
            }
            else
               g_sellProfitLockDone = true;
         }
      }
   }
}

void ManageTrailingAfterBE()
{
   double avgCandleSize = CalculateAverageCandleSize();
   if(avgCandleSize <= 0.0)
      return;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   if(HasOpenPosition(POSITION_TYPE_BUY))
   {
      if(IsSimulationMode())
      {
         if(g_simBuyOpen && g_buyTrailActive)
         {
            double proposedSL = NormalizeDouble(bid - (2.0 * avgCandleSize), _Digits);
            if(proposedSL > g_simBuySL)
            {
               g_simBuySL = proposedSL;
               NotifySimulation("SIM BUY trailing SL | avgCandle=" + DoubleToString(avgCandleSize, _Digits) +
                                " | newSL=" + DoubleToString(g_simBuySL, _Digits));
            }
         }
      }
      else
      {
         ulong ticket = 0;
         if(GetPositionTicketByType(POSITION_TYPE_BUY, ticket) && PositionSelectByTicket(ticket))
         {
            double currentSL = PositionGetDouble(POSITION_SL);
            double currentTP = PositionGetDouble(POSITION_TP);
            if(g_buyTrailActive)
            {
               double proposedSL = NormalizeDouble(bid - (2.0 * avgCandleSize), _Digits);
               if(proposedSL > currentSL)
               {
                  trade.SetDeviationInPoints(SlippagePoints);
                  if(trade.PositionModify(ticket, proposedSL, currentTP))
                     Print("BUY trailing SL updated. NewSL=", proposedSL);
                  else
                     Print("BUY trailing modify failed. retcode=", trade.ResultRetcode(),
                           " desc=", trade.ResultRetcodeDescription());
               }
            }
         }
      }
   }

   if(HasOpenPosition(POSITION_TYPE_SELL))
   {
      if(IsSimulationMode())
      {
         if(g_simSellOpen && g_sellTrailActive)
         {
            double proposedSL = NormalizeDouble(ask + (2.0 * avgCandleSize), _Digits);
            if(g_simSellSL == 0.0 || proposedSL < g_simSellSL)
            {
               g_simSellSL = proposedSL;
               NotifySimulation("SIM SELL trailing SL | avgCandle=" + DoubleToString(avgCandleSize, _Digits) +
                                " | newSL=" + DoubleToString(g_simSellSL, _Digits));
            }
         }
      }
      else
      {
         ulong ticket = 0;
         if(GetPositionTicketByType(POSITION_TYPE_SELL, ticket) && PositionSelectByTicket(ticket))
         {
            double currentSL = PositionGetDouble(POSITION_SL);
            double currentTP = PositionGetDouble(POSITION_TP);
            if(g_sellTrailActive)
            {
               double proposedSL = NormalizeDouble(ask + (2.0 * avgCandleSize), _Digits);
               if(proposedSL < currentSL)
               {
                  trade.SetDeviationInPoints(SlippagePoints);
                  if(trade.PositionModify(ticket, proposedSL, currentTP))
                     Print("SELL trailing SL updated. NewSL=", proposedSL);
                  else
                     Print("SELL trailing modify failed. retcode=", trade.ResultRetcode(),
                           " desc=", trade.ResultRetcodeDescription());
               }
            }
         }
      }
   }
}

void ManagePositions()
{
   double upper[];
   double middle[];
   double lower[];

   if(!ReadBands(1, 1, upper, middle, lower))
      return;

   if(!HasAnyOpenPosition())
      g_exitAtBEArmed = false;

   ManageManualBreakEvenAtZero();
   ManageBreakEven(upper[0], middle[0], lower[0]);
   ManageProfitLock(upper[0], middle[0], lower[0]);
   ManageTrailingAfterBE();

   double buyTarget  = CalculateBuyTarget(upper[0], middle[0]);
   double sellTarget = CalculateSellTarget(lower[0], middle[0]);
   double bid        = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask        = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double close1     = iClose(_Symbol, GetTradingTimeframe(), 1);

   if(g_exitAtBEArmed)
   {
      if(HasOpenPosition(POSITION_TYPE_BUY))
      {
         double entry = IsSimulationMode() ? g_simBuyEntry : 0.0;
         if(!IsSimulationMode())
         {
            ulong ticket = 0;
            if(GetPositionTicketByType(POSITION_TYPE_BUY, ticket) && PositionSelectByTicket(ticket))
               entry = PositionGetDouble(POSITION_PRICE_OPEN);
         }

         if(entry > 0.0 && bid >= entry)
         {
            if(CloseBuyPosition("Exit at BE request"))
               g_exitAtBEArmed = false;
            return;
         }
      }

      if(HasOpenPosition(POSITION_TYPE_SELL))
      {
         double entry = IsSimulationMode() ? g_simSellEntry : 0.0;
         if(!IsSimulationMode())
         {
            ulong ticket = 0;
            if(GetPositionTicketByType(POSITION_TYPE_SELL, ticket) && PositionSelectByTicket(ticket))
               entry = PositionGetDouble(POSITION_PRICE_OPEN);
         }

         if(entry > 0.0 && ask <= entry)
         {
            if(CloseSellPosition("Exit at BE request"))
               g_exitAtBEArmed = false;
            return;
         }
      }
   }

   if(IsSimulationMode())
   {
      if(g_simBuyOpen && g_simBuyTP > 0.0 && bid >= g_simBuyTP)
      {
         Print("SIM BUY money TP reached. bid=", bid, " target=", g_simBuyTP);
         CloseBuyPosition("SIM BUY money TP reached");
         return;
      }

      if(g_simSellOpen && g_simSellTP > 0.0 && ask <= g_simSellTP)
      {
         Print("SIM SELL money TP reached. ask=", ask, " target=", g_simSellTP);
         CloseSellPosition("SIM SELL money TP reached");
         return;
      }
   }

   if(UseBollingerPercentTarget && !g_buyDisableBandTarget && HasOpenPosition(POSITION_TYPE_BUY))
   {
      if(bid >= buyTarget || close1 >= buyTarget)
      {
         Print("BUY target reached. bid=", bid, " close1=", close1, " target=", buyTarget);
         if(CloseBuyPosition("BUY target reached") && AllowReverseAtTarget && !HasOpenPosition(POSITION_TYPE_SELL))
            OpenSell("Reverse SELL at BUY target");
      }
   }

   if(UseBollingerPercentTarget && !g_sellDisableBandTarget && HasOpenPosition(POSITION_TYPE_SELL))
   {
      if(ask <= sellTarget || close1 <= sellTarget)
      {
         Print("SELL target reached. ask=", ask, " close1=", close1, " target=", sellTarget);
         if(CloseSellPosition("SELL target reached") && AllowReverseAtTarget && !HasOpenPosition(POSITION_TYPE_BUY))
            OpenBuy("Reverse BUY at SELL target");
      }
   }
}

void ProcessClosedBarSignals()
{
   double upper[];
   double middle[];
   double lower[];
   if(!ReadBands(1, 2, upper, middle, lower))
      return;

   double closeCurrent = iClose(_Symbol, GetTradingTimeframe(), 1);
   double closePrevious = iClose(_Symbol, GetTradingTimeframe(), 2);
   datetime signalBarTime = iTime(_Symbol, GetTradingTimeframe(), 1);

   if(signalBarTime == 0)
      return;

   bool bullishCross = DetectBullishCross(closePrevious, closeCurrent, middle[1], middle[0]);
   bool bearishCross = DetectBearishCross(closePrevious, closeCurrent, middle[1], middle[0]);

   if(signalBarTime == g_lastSignalBarTime)
      return;

   if(CloseOnOppositeCross)
   {
      if(bearishCross && HasOpenPosition(POSITION_TYPE_BUY))
         CloseBuyPosition("Opposite bearish cross");

      if(bullishCross && HasOpenPosition(POSITION_TYPE_SELL))
         CloseSellPosition("Opposite bullish cross");
   }

   if(IsTradingBlockedByRange())
   {
      if(bullishCross || bearishCross)
         Print("New entries blocked: market state is RANGO and AllowTradingInRange=false");
      return;
   }

   if(bullishCross)
   {
      g_lastSignalBarTime = signalBarTime;
      OpenBuy("Bullish cross above middle band");
      return;
   }

   if(bearishCross)
   {
      g_lastSignalBarTime = signalBarTime;
      OpenSell("Bearish cross below middle band");
      return;
   }
}
