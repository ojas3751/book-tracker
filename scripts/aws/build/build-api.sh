#!/bin/bash
# =============================================================================
# Rails を、EC2 で広げてすぐ起動できる形に固める（組み立て用の Docker の中で実行される）
# =============================================================================
#
# scripts/aws/lib.ps1 の Publish-AppBuild が、次のフォルダをつないで呼ぶ:
#   /src    Rails のソース（読むだけ。手元の backend/ の、Git の対象のファイルを写したもの。
#           コミット前の変更と、まだ add していない新しいファイルも入る。.gitignore で外したものは入らない）
#   /tools  MySQL 公式の mysql と mysqldump（DB の退避と復元に使う。要件定義書 7.4）
#   /out    できたものを置く
#
# できるもの:
#   /out/api.tar.gz        Rails のソース＋組み立てた gem（vendor/bundle）＋ mysql と mysqldump（bin-tools/）
#   /out/build-info.json   組み立てたときの Amazon Linux と Ruby の版（EC2 で照らし合わせる）
set -euo pipefail

# EC2 で動かす場所（remote/common.sh の APP_DIR）と同じ場所で組み立てる。
# 下の bootsnap の下ごしらえの結果は、ファイルの場所ごとに記録されるので、場所が違うと使われない
app_dir=/opt/booktracker/app
rm -rf "$app_dir"
mkdir -p "$app_dir"
cp -a /src/. "$app_dir/"
cd "$app_dir"

# 本番で使う部品だけを、アプリのフォルダの中（vendor/bundle）に入れる。
# deployment モードは Gemfile.lock と食い違えば止まる（手元で試した版と同じものだけを入れる）
bundle config set --local deployment true
bundle config set --local without 'development test'
bundle config set --local path vendor/bundle
bundle install --jobs 4 --retry 3

# 起動を速くするための下ごしらえ（Rails の標準の手順）
bundle exec bootsnap precompile --gemfile app/ lib/ config/

# 組み立ての途中のファイルは運ばない（tmp/cache は bootsnap の下ごしらえの結果なので運ぶ）
rm -rf vendor/bundle/ruby/*/cache vendor/bundle/ruby/*/build_info log/*.log
find vendor/bundle -name '*.o' -delete

mkdir -p bin-tools
install -m 755 /tools/mysql /tools/mysqldump bin-tools/

tar -czf /out/api.tar.gz .

al_release="$(rpm -q --qf '%{VERSION}.%{RELEASE}' system-release | sed 's/\.amzn2023$//')"
ruby_rpm="$(rpm -q --qf '%{VERSION}-%{RELEASE}' ruby4.0)"
mysql_version="$(bin-tools/mysqldump --version | sed -E 's/.*Ver ([0-9.]+).*/\1/')"
cat > /out/build-info.json <<EOF
{
  "amazon_linux_release": "$al_release",
  "ruby_package": "ruby4.0-$ruby_rpm",
  "ruby_version": "$(ruby -e 'print RUBY_VERSION')",
  "mysql_tools_version": "$mysql_version"
}
EOF
cat /out/build-info.json
