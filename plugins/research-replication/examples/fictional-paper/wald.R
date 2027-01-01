# 論文的式 (1)，模擬用它。formula-check.R 照式 (1) 另外寫了一份，不用這一份。
p <- 0.1

# x 個成功時的區間，以及它和 p 的關係。
wald <- function(x, n, multiplier = 1.96) {
  h <- x / n
  half <- multiplier * sqrt(h * (1 - h) / n)
  data.frame(coverage = h - half <= p & p <= h + half, below = h + half < p, above = h - half > p, width = 2 * half)
}
