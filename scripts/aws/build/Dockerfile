# =============================================================================
# Rails の部品（gem）を、EC2 と同じ Linux で組み立てるための Docker（要件定義書 7.4）
# =============================================================================
#
# scripts/aws/lib.ps1 の Publish-AppBuild が使う。手で動かすことはない。
#
# EC2 と同じ材料で組み立てる:
#   ・Amazon Linux の版は、リポジトリ直下の .amazon-linux-version（EC2 の AMI も同じファイルを読む）
#   ・Ruby は、EC2 と同じ Amazon Linux の公式パッケージ（ruby4.0）
#   ・CPU は x86（EC2 の t3.micro と同じ）
# Docker Hub の amazonlinux は版の番号付きのイメージが遅れて出るので、AWS 公式の public.ecr.aws を使う。
ARG AMAZON_LINUX_RELEASE
FROM --platform=linux/amd64 public.ecr.aws/amazonlinux/amazonlinux:${AMAZON_LINUX_RELEASE}

# 組み立てにだけ使う道具（EC2 には入れない。要件定義書 7.4 の「入れるもの」）
#   ruby4.0-devel、gcc、make  … C で書かれた部品（puma、bcrypt、trilogy など）を組み立てる
#   openssl-devel             … trilogy が暗号化した接続に使う
#   tar、gzip、findutils      … 組み立てたものを片付けて固める
RUN dnf install -y ruby4.0 ruby4.0-devel gcc make openssl-devel tar gzip findutils \
 && dnf clean all

WORKDIR /build
