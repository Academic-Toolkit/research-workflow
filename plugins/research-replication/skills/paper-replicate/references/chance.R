# 比例的格子：兩邊其實相同時，判成「一致」的機會有多大。跑正式模擬之前，用它決定我們要跑幾次。
#
#   source("chance.R")
#   chance(p = .05, paper_reps = 500, reps = 20000, digits = 3, margin = .02)
#
# 做法是模擬：兩邊都從比例 p 抽，照判定工具的規則算差距的 90% 區間（Newcombe, 1998），看有多常整個落在門檻內。
# 論文印的數字不一定是真正的比例，所以多試幾個 p。
chance <- function(p, paper_reps, reps, digits, margin, runs = 1e5) {
  z <- qnorm(.95)
  wilson <- function(x, n, side) {
    (x + z^2 / (2 * n) + side * z * sqrt(x * (1 - x) / n + z^2 / (4 * n^2))) / (1 + z^2 / n)
  }
  paper <- round(rbinom(runs, paper_reps, p) / paper_reps, digits)
  ours <- rbinom(runs, reps, p) / reps
  rounding <- z^2 * 10^(-2 * digits) / 12
  low <- ours - paper - sqrt((ours - wilson(ours, reps, -1))^2 + (wilson(paper, paper_reps, 1) - paper)^2 + rounding)
  high <- ours - paper + sqrt((wilson(ours, reps, 1) - ours)^2 + (paper - wilson(paper, paper_reps, -1))^2 + rounding)
  mean(low >= -margin & high <= margin)
}
