import { execSync } from "node:child_process";
import path from "node:path";

// テストを始める前に、E2E 用の DB を空にする。前の実行で登録した本が残ると、「登録済み」で失敗するため。
// Rails の起動のときにも作り直すが、起動したままの Rails を使い回すことがあるので、ここでも作り直す
export default function globalSetup() {
  const root = path.resolve(__dirname, "../..");
  // 手元では E2E 用のコンテナの中で、CI では Rails を直接動かす
  const [command, cwd] = process.env.CI
    ? ["bin/rails e2e:reset", path.join(root, "backend")]
    : ["docker compose exec -T api-e2e bin/rails e2e:reset", root];
  execSync(command, { cwd, stdio: "inherit" });
}
