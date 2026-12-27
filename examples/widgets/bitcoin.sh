#!/bin/sh
# Bitcoin over the last day, from CoinGecko's public API (no key). Uses jq, which ships with macOS 15 and later.
curl -sf --max-time 10 'https://api.coingecko.com/api/v3/coins/bitcoin/market_chart?vs_currency=usd&days=1' |
  jq -ce '{title: "Bitcoin, 24 h", value: "$\(.prices[-1][1] | floor)", points: [.prices[][1]]}'
