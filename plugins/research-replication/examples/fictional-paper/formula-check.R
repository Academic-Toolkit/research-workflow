# 層級 1：不用模擬，把二項分配的每一種結果加總，得到涵蓋率與平均寬度的真值，再和模擬的結果比。
# 這裡不呼叫 wald()，照式 (1) 另外寫一次。
# 在 examples/fictional-paper 執行：Rscript formula-check.R
exact <- function(n, p = 0.1) {
  total <- c(coverage = 0, below = 0, above = 0, width = 0)
  for (x in 0:n) {
    h <- x / n
    se <- sqrt(h * (1 - h) / n)
    lower <- h - 1.96 * se
    upper <- h + 1.96 * se
    chance <- choose(n, x) * p^x * (1 - p)^(n - x)
    total <- total + chance * c(lower <= p && upper >= p, upper < p, lower > p, upper - lower)
  }
  total
}
cells <- read.csv("results/comparison.csv")
cells$exact <- unlist(lapply(c(20, 30, 50, 80, 100), exact))
se <- ifelse(is.na(cells$mcse), sqrt(cells$exact * (1 - cells$exact) / cells$reps), cells$mcse)
cells$z <- (cells$ours - cells$exact) / se
print(data.frame(cell = cells$cell, paper = cells$paper, ours = cells$ours, exact = round(cells$exact, 4), z = round(cells$z, 2)))
stopifnot(max(abs(cells$z)) < 4)
cat("20 格都在真值的 4 個標準誤之內\n")
