# Профиль iGPU. На этой машине Radeon Vega 10 стартует с BOOTUP_DEFAULT,
# и в игре частота держалась ~640 МГц из доступных 1400 (замер по
# MangoHud). 3D_FULL_SCREEN включает профиль для полноэкранной 3D,
# power_dpm_force_performance_level=high снимает ограничение DPM.
#
# Файлы принадлежат root, поэтому значения пишет udev при добавлении
# PCI-устройства amdgpu: отдельный сервис не нужен.
#
# Цена: на батарее карта не уходит в низкие состояния, расход и нагрев
# выше. Откат — удалить правило (или строку high) и пересобрать.

{ ... }:

{
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="pci", DRIVERS=="amdgpu", ATTR{power_dpm_force_performance_level}="high"
    ACTION=="add", SUBSYSTEM=="pci", DRIVERS=="amdgpu", ATTR{pp_power_profile_mode}="1"
  '';
}
