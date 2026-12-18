# =============================================================================
# EC2（サーバー本体）
# =============================================================================
#
# 料金がかかるのはここから（動かしている間だけ）:
#   EC2 本体、ディスク（EBS）、自動で付くパブリック IPv4

# Amazon Linux の版（リリースの番号）は、リポジトリ直下の .amazon-linux-version にだけ書く。
# Rails の部品を組み立てる Docker（scripts/aws/build/）も同じファイルを読むので、版がずれない（要件定義書 7.4）。
locals {
  amazon_linux_release = trimspace(file("${path.module}/../.amazon-linux-version"))
}

# サーバーの中身（OS）として、決めた版の Amazon Linux 2023 を探す。
# data は「作る」のではなく「既にあるものを調べる」ためのブロック。
# 版を固定するので、「いつも最新」にはならない。新しい版が出たかは、載せるスクリプト（scripts/aws/lib.ps1）が知らせる。
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"] # AWS 自身が公開しているものだけ

  filter {
    # 例: al2023-ami-2023.12.20261210.0-kernel-6.18-x86_64
    # 最小構成版（al2023-ami-minimal-...）は名前が違うので、ここには当たらない。
    name   = "name"
    values = ["al2023-ami-${local.amazon_linux_release}-kernel-${var.kernel_version}-x86_64"]
  }
}

resource "aws_instance" "web" {
  ami           = data.aws_ami.al2023.id
  instance_type = var.instance_type

  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.web.id]
  iam_instance_profile   = aws_iam_instance_profile.ec2.name

  # CPU の借り越しをしない設定。借り越しの追加料金が出ないかわりに、
  # CPU を使う権利（CPU クレジット）が尽きると、CPU 1つあたり 10% の速さに落ちる。
  # 作った直後は権利が 0 なので、最初の準備は少し遅い。
  credit_specification {
    cpu_credits = "standard"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_size
    encrypted   = true # 保存されるデータを暗号化する。追加料金はかからない
  }

  # サーバーの中から自分の情報を読む仕組み（メタデータ）を、安全な方式（IMDSv2）に限る。
  metadata_options {
    http_tokens = "required"
  }

  # サーバーを作った直後に1回だけ実行される手順（ユーザーデータ）。
  # 中身は ec2-setup/user-data.sh.tftpl。Ruby・nginx・CloudWatch エージェントを入れ、
  # nginx、Rails の起動の仕組み、エラーの記録の送り方を設定する。
  # アプリそのものは、載せるスクリプト（scripts/aws/）が後から入れる。
  # templatefile は、テンプレートの ${...} の場所に、下の値（各ファイルの中身）を入れて1つにする。
  user_data = templatefile("${path.module}/ec2-setup/user-data.sh.tftpl", {
    nginx_conf = file("${path.module}/ec2-setup/nginx.conf")
    api_unit   = file("${path.module}/ec2-setup/booktracker-api.service")
    api_run    = file("${path.module}/ec2-setup/run.sh")
    cw_config = templatefile("${path.module}/ec2-setup/cloudwatch-agent.json.tftpl", {
      log_group_name = local.log_group_name
    })
  })

  # ユーザーデータを書き換えたら、サーバーを作り直す（作った直後にしか実行されないため）。
  user_data_replace_on_change = true

  # 外への通り道ができてから EC2 を作る。ユーザーデータは起動してすぐにソフトをダウンロードするので、
  # 通り道が無かったり、途中で切り替わったりすると、そこで止まる（1回しか実行されない）。
  # 書かないと、Terraform はこれらと EC2 を同時に作り始める。
  depends_on = [
    aws_route_table_association.public,
    aws_vpc_security_group_egress_rule.all_out,
    aws_vpc_endpoint.s3,
  ]

  tags = {
    Name = "${var.name_prefix}-web"
  }
}
