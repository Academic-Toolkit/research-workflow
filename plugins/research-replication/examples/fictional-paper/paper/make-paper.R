# 產生虛構論文的表 1。真的論文不會附這支程式；這裡附上，是為了讓讀者知道答案。
#
# 故意放進兩件事：
#   1. 程式的倍數用 2，論文的內文寫 1.96。
#   2. 排版時 n = 30 的涵蓋率 .809 印成 .890。
#
# 在 examples/fictional-paper 執行：Rscript paper/make-paper.R
p <- 0.1
reps <- c("20" = 10000, "30" = 10000, "50" = 10000, "80" = 10000, "100" = 200)
set.seed(20260101)
table1 <- do.call(rbind, lapply(names(reps), function(name) {
  n <- as.integer(name)
  h <- rbinom(reps[[name]], n, p) / n
  half <- 2 * sqrt(h * (1 - h) / n)
  data.frame(n = n, reps = reps[[name]], coverage = mean(h - half <= p & p <= h + half),
             below = mean(h + half < p), above = mean(h - half > p), width = mean(2 * half))
}))
stopifnot(sprintf("%.3f", table1$coverage[table1$n == 30]) == "0.809")
table1$coverage[table1$n == 30] <- 0.890
for (name in c("coverage", "below", "above", "width")) table1[[name]] <- sprintf("%.3f", table1[[name]])
write.csv(table1, "paper/table1.csv", row.names = FALSE, quote = FALSE)
print(table1)
