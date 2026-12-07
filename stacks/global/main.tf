# The global stack: account-wide resources (spec 002). It only wires modules together.
locals {
  tags = {
    env   = "shared"
    stack = "global"
  }
}
