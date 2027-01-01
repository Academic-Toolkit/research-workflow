# 重跑表 1 的模擬，寫出 comparison.csv。只用 R 內建的函式，幾秒鐘跑完。
# 在 examples/fictional-paper 執行：Rscript simulate.R [輸出的檔案]
source("wald.R")
output <- c(commandArgs(trailingOnly = TRUE), "results/comparison.csv")[1]
reps <- 20000
paper <- read.csv("paper/table1.csv")

cells <- do.call(rbind, lapply(seq_len(nrow(paper)), function(i) {
  n <- paper$n[i]
  set.seed(1000 + n)
  result <- wald(rbinom(reps, n, p), n)
  data.frame(table = "1", cell = paste("n =", n, c("涵蓋率", "整個低於 p", "整個高於 p", "寬度")),
             metric = c("coverage", "miss", "miss", "width"),
             kind = c("proportion", "proportion", "proportion", "mean"),
             paper = unlist(paper[i, c("coverage", "below", "above", "width")]), digits = 3, paper_reps = paper$reps[i],
             ours = round(colMeans(result), 6),
             mcse = c(NA, NA, NA, signif(sd(result$width) / sqrt(reps), 4)), reps = reps)
}))
write.csv(cells, output, row.names = FALSE, fileEncoding = "UTF-8")
