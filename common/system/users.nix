{ pkgs, username, ... }:
{
  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.${username} = {
    # Initial password only, never resets existing accounts; SSH stays key-only.
    initialPassword = "0";
    isNormalUser = true;
    # Bootstrap key so fresh laptop is reachable without synced ~/.ssh.
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHhPmnp+l2jntPqGQQLmsMD3vVSjNNiZiXg57yI9Ya/K spliterash@main"
    ];
    description = username;
    shell = pkgs.zsh;
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
  };
}
