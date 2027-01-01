# 論文的寬度比我們的大約 2%。比較幾種可能的算法，看哪一種和論文印的數字相符。
# 每一種的寬度都用二項分配直接加總，沒有我們的模擬誤差；z 只含論文的模擬誤差與捨入。
# 在 examples/fictional-paper 執行：Rscript width-check.R
paper <- read.csv("paper/table1.csv")
p <- 0.1
moments <- function(n, multiplier, divisor) {
  h <- (0:n) / n
  width <- 2 * multiplier * sqrt(h * (1 - h) / divisor)
  chance <- dbinom(0:n, n, p)
  mean <- sum(chance * width)
  c(mean = mean, sd = sqrt(sum(chance * width^2) - mean^2))
}
ways <- list("1.96（論文的內文）" = function(n) c(1.96, n), "2" = function(n) c(2, n),
             "t 分位數" = function(n) c(qt(.975, n - 1), n), "1.96，除以 n − 1" = function(n) c(1.96, n - 1))
for (name in names(ways)) {
  m <- sapply(paper$n, function(n) { w <- ways[[name]](n); moments(n, w[1], w[2]) })
  z <- (paper$width - m["mean", ]) / sqrt(m["sd", ]^2 / paper$reps + 0.001^2 / 12)
  cat(sprintf("%-20s 寬度 %s   z %s\n", name, paste(sprintf("%.4f", m["mean", ]), collapse = " "), paste(sprintf("%5.1f", z), collapse = " ")))
}
