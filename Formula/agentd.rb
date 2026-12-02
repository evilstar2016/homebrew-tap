require "download_strategy"

# 私有仓库 release 资产下载：用 HOMEBREW_GITHUB_API_TOKEN（或 gh 的登录令牌）经 GitHub API 取资产。
class AgentsHubPrivateReleaseStrategy < CurlDownloadStrategy
  def initialize(url, name, version, **meta)
    super
    m = %r{github\.com/([^/]+/[^/]+)/releases/download/([^/]+)/(.+)}.match(url)
    raise CurlDownloadStrategyError, "URL 不是 GitHub release 资产: #{url}" unless m

    @repo, @tag, @asset = m[1], m[2], m[3]
  end

  def _fetch(url:, resolved_url:, timeout:)
    token = ENV["HOMEBREW_GITHUB_API_TOKEN"].to_s
    token = Utils.safe_popen_read("gh", "auth", "token").strip if token.empty? && which("gh")
    raise CurlDownloadStrategyError, "需要设置 HOMEBREW_GITHUB_API_TOKEN（有 repo 读权限）或先 gh auth login" if token.empty?

    api = "https://api.github.com/repos/#{@repo}"
    release = JSON.parse(Utils.safe_popen_read("curl", "-fsSL", "-H", "Authorization: token #{token}",
                                               "#{api}/releases/tags/#{@tag}"))
    asset = release["assets"].find { |a| a["name"] == @asset }
    raise CurlDownloadStrategyError, "release #{@tag} 中没有 #{@asset}" unless asset

    curl_download "#{api}/releases/assets/#{asset["id"]}", "--header", "Authorization: token #{token}",
                  "--header", "Accept: application/octet-stream", to: temporary_path, timeout: timeout
  end
end

class Agentd < Formula
  desc "agents-hub 节点守护进程（agentd）与 run-worker"
  homepage "https://github.com/evilstar2016/agents-hub"
  version "0.10.2"
  license :cannot_represent

  on_macos do
    on_arm do
      url "https://github.com/evilstar2016/agents-hub/releases/download/v0.10.2/agents-hub-node-0.10.2-darwin-arm64.tar.gz",
          using: AgentsHubPrivateReleaseStrategy
      sha256 "eeac296fc75c5398bbb6673da5617db7f090807306fd442b6c565f0eeb1efa9e"
    end
    on_intel do
      url "https://github.com/evilstar2016/agents-hub/releases/download/v0.10.2/agents-hub-node-0.10.2-darwin-amd64.tar.gz",
          using: AgentsHubPrivateReleaseStrategy
      sha256 "447b2d8c2b3e5cdf7ed26d7ca9ce0cb25481561e6ba90a70cb9c8898661bca9e"
    end
  end

  def install
    # 整个节点包放进 libexec（bridge、acceptance 等与 bin 相对定位），再链接可执行文件
    libexec.install Dir["*"]
    bin.install_symlink libexec/"bin/agentd", libexec/"bin/run-worker"
  end

  test do
    assert_predicate bin/"agentd", :executable?
    system bin/"agentd", "--help"
  end
end
