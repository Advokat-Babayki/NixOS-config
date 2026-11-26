# Лимит APU. Штатные 15 Вт STAPM делят CPU и iGPU, из-за чего в игре
# iGPU держался ~640 МГц, а CPU был занят на 84–100%. 25 Вт — компромисс,
# выбранный владельцем (в игре было 74–76 °C, максимум 84).
#
# НЕ ПРОВЕРЕНО: доступ к SMU на Picasso. Модуля ryzen_smu в nixpkgs нет,
# ryzenadj уходит в fallback на /dev/mem, которому нужен root. Если после
# переключения `systemctl status ryzenadj` покажет ошибку доступа —
# юнит удалить: лимиты всё равно живут только до перезагрузки.
#
# Откат: перезагрузка. Юнит oneshot, с префиксом "-", чтобы недоступный
# SMU не помечал загрузку failed.

{ pkgs, ... }:

{
  systemd.services.ryzenadj = {
    description = "RyzenAdj: лимит APU 25 Вт";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "-${pkgs.ryzenadj}/bin/ryzenadj --stapm-limit=25000 --fast-limit=25000 --slow-limit=25000";
    };
  };
}
