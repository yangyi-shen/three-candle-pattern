// This project implements closing strategy B.

#include <Trade\Trade.mqh>
#include <Trade\SymbolInfo.mqh>

// input parameters
input double TransactionSize = 0.05; // TransactionSize: size of each BUY/SELL order
input int ClosePositionCandles = 3; // ClosePositionCandles: num. candles in pos. direction after which to close position
input long MagicNumber = 10000; // MagicNumber: identifier for EA to distinguish it from other simultaneously running EAs

// enums
enum TRADING_SIGNAL
  {
   SIGNAL_BUY = 1,
   SIGNAL_NOT = 0,
   SIGNAL_SELL = -1
  };
enum CLOSING_SIGNAL
  {
   SIGNAL_CLOSE = 1,
   SIGNAL_KEEP_OPEN = 0
  };
enum CANDLE_STATUS
  {
   STATUS_BULLISH = 1,
   STATUS_NEUTRAL = 0,
   STATUS_BEARISH = -1
  };
enum POSITION_SIDE
  {
   SIDE_BUY = 1,
   SIDE_SELL = 0
  };

// global variables
TRADING_SIGNAL CurrentTradingSignal = SIGNAL_NOT;
CLOSING_SIGNAL CurrentClosingSignal = SIGNAL_KEEP_OPEN;
datetime LastBarTime = 0;

// service objects
CTrade      TradeObject; // used to perform trades

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   Print("TransactionSize = ", TransactionSize);
   Print("ClosePositionCandles = ", ClosePositionCandles);

   TradeObject.SetExpertMagicNumber(MagicNumber);
   TradeObject.LogLevel(LOG_LEVEL_ERRORS);

   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
  {
   datetime currentBarTime = iTime(NULL, _Period, 0);
   if(LastBarTime != currentBarTime)
     {
      OnNewBar();
      LastBarTime = currentBarTime;
     }


  }

// called by OnTick() when new bar detected
void OnNewBar()
  {
   UpdateTradingSignal();
   UpdateClosingSignal();
   HandleTrade();
   HandleClosePosition();
  }

// check if pattern applies and update CurrentTradingSignal accordingly
void UpdateTradingSignal()
  {
// array to hold 3 latest candle statuses we compute signal from
   int candleStatuses[3];
   int buyCandlePattern[3] = {1, 1, -1};
   int sellCandlePattern[3] = {-1, -1, 1};
   int index_placeholder = 1;
   int candles_placeholder = 0;

// loop over candles until we have 3 statuses
   while(true)
     {
      // if we already have enough candle statuses, break loop
      if(candles_placeholder >= 3)
        {
         break;
        }

      CANDLE_STATUS candleStatus = CheckCandleStatus(index_placeholder);

      // if candle has 0 spread, skip
      if(candleStatus == STATUS_NEUTRAL)
        {
         index_placeholder++;
         continue;
        }

      // otherwise, add to candleStatuses
      else
        {
         index_placeholder++;
         candleStatuses[candles_placeholder] = candleStatus;
         candles_placeholder++;
        }
     }

// update signal according to detected pattern
   if(compareCandleArrays(candleStatuses, buyCandlePattern))
     {
      CurrentTradingSignal = SIGNAL_BUY;
      return;
     }
   if(compareCandleArrays(candleStatuses, sellCandlePattern))
     {
      CurrentTradingSignal = SIGNAL_SELL;
      return;
     }

// if no pattern matched, set signal to NOT
   CurrentTradingSignal = SIGNAL_NOT;
  }

// check if ClosePositionCandles has occured and update CurrentClosingSignal accordingly
void UpdateClosingSignal()
  {
   bool includesBearish = false;

// loop over last ClosePositionCandles number of candles and if includes bear, update includesBearish
   for(int i = 1; i <= ClosePositionCandles; i++)
     {
      if(CheckCandleStatus(i) == STATUS_BEARISH)
        {
         includesBearish = true;
        }
     }

// if last ClosePositionCandles are all bullish, update signal to close
   if(includesBearish == false)
     {
      CurrentClosingSignal = SIGNAL_CLOSE;
     }
// else, set to keep open
   else
     {
      CurrentClosingSignal = SIGNAL_KEEP_OPEN;
     }
  }

// check status of candle at index and return corresponding CANDLE_STATUS
CANDLE_STATUS CheckCandleStatus(int index)
  {
   double candleOpen = iOpen(_Symbol, _Period, index);
   double candleClose = iClose(_Symbol, _Period, index);
   double candleSpread = candleClose - candleOpen;

   if(candleSpread > 0)
     {
      return STATUS_BULLISH;
     }

   if(candleSpread < 0)
     {
      return STATUS_BEARISH;
     }

   return STATUS_NEUTRAL;
  }

// compare candle arrays
// assume passed arrays will both be length 3 for simplicity; MQL5 does not allow non-dynamic array parameters
bool compareCandleArrays(const int &arr1[], const int &arr2[])
  {
   for(int i = 0; i < 3; ++i)
     {
      if(arr1[i] != arr2[i])
        {
         return false;
        }
     }
   return true;
  }

// execute trade based on trading signal
void HandleTrade()
  {
   bool hasBuyPosition = CheckHasPosition(SIDE_BUY);
   bool hasSellPosition = CheckHasPosition(SIDE_SELL);

// execute trades if signal appropriate and no existing position in relevant direction
   if(CurrentTradingSignal == SIGNAL_BUY && hasBuyPosition == false)
     {
      TradeObject.Buy(TransactionSize, _Symbol);
      Print("Took BUY position at ", SymbolInfoDouble(_Symbol, SYMBOL_ASK));
     }
   if(CurrentTradingSignal == SIGNAL_SELL && hasSellPosition == false)
     {
      TradeObject.Sell(TransactionSize, _Symbol);
      Print("Took SELL position at ", SymbolInfoDouble(_Symbol, SYMBOL_BID));
     }
  }

// check if EA has a BUY/SELL position
bool CheckHasPosition(POSITION_SIDE side)
  {
// loop through positions and check if there is one of type BUY
   if(CheckPositionsExist())
     {
      for(int i = 0; i < PositionsTotal(); i++)
        {
         // select position for use with PositionGetInteger
         ulong ticket = PositionGetTicket(i);
         if(PositionSelectByTicket(ticket))
           {
            // filter for positions from other EA instances
            string positionSymbol = PositionGetString(POSITION_SYMBOL);
            long   positionMagic  = PositionGetInteger(POSITION_MAGIC);
            if(positionSymbol != _Symbol || positionMagic != MagicNumber)
               continue;

            if(side == SIDE_BUY)
              {
               return PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
              }
            if(side == SIDE_SELL)
              {
               return PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_SELL;
              }
           }
        }
     }

   return false;
  }

// close position based on closing signal
void HandleClosePosition()
  {
// skip if signal is to keep open, or no positions to close
   if(CurrentClosingSignal == SIGNAL_KEEP_OPEN)
     {
      return;
     }
   if(CheckPositionsExist() == false)
     {
      return;
     }

// close all positions (max. 1 BUY and 1 SELL position)
   int numPositions = PositionsTotal();

// loop through each open position and close
   for(int i = 0; i < numPositions; i++)
     {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
        {
         string positionSymbol = PositionGetString(POSITION_SYMBOL);
         long   positionMagic  = PositionGetInteger(POSITION_MAGIC);
         if(positionSymbol == _Symbol && positionMagic == MagicNumber)
            TradeObject.PositionClose(ticket, 100); // set high slippage, as we want to close position regardless of price
        }
     }
  }

// check if Expert Trader current holds any positions
bool CheckPositionsExist()
  {
   int total = PositionsTotal();
   for(int i = 0; i < total; i++)
     {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
        {
         string positionSymbol = PositionGetString(POSITION_SYMBOL);
         long   positionMagic  = PositionGetInteger(POSITION_MAGIC);
         if(positionSymbol == _Symbol && positionMagic == MagicNumber)
            return true;
        }
     }
   return false;
  }
//+------------------------------------------------------------------+
