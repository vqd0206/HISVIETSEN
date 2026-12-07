INSERT INTO HIS_CONFIG (KEY, DEFAULT_VALUE, DESCRIPTION, CONFIG_CODE, MODULE_LINKS)
SELECT 'MOS.HIS_TREATMENT.RESTRICT_SEARCH_STORED_RECORD', '0',
'Chặn tìm kiếm hồ sơ điều trị đã lưu trữ (0: Tắt, 1: Bật).'|| CHR(13) || CHR(10) ||
'Khi bật: Hồ sơ điều trị và Giám định HSBA không hiển thị hồ sơ đã lưu trữ trừ khi có phiếu mượn còn hiệu lực.'|| CHR(13) || CHR(10) ||
'Buồng bệnh ẩn option BN vào trong khoảng.'|| CHR(13) || CHR(10) ||
'Tài khoản quản trị hệ thống không bị ảnh hưởng.', '01279', ',HIS.Desktop.Plugins.HisTreatmentFile,HIS.Desktop.Plugins.BedRoomWithIn,'
FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM HIS_CONFIG WHERE KEY = 'MOS.HIS_TREATMENT.RESTRICT_SEARCH_STORED_RECORD');

INSERT INTO HIS_CONFIG (KEY, DEFAULT_VALUE, DESCRIPTION, CONFIG_CODE, MODULE_LINKS)
SELECT 'MOS.HIS_TREATMENT.RESTRICT_SEARCH_OTHER_DEPARTMENT', '0',
'Chặn tìm kiếm hồ sơ điều trị của khoa khác (0: Tắt, 1: Bật).'|| CHR(13) || CHR(10) ||
'Khi bật: chỉ hiển thị hồ sơ chưa lưu trữ mà khoa cuối cùng = khoa đang làm việc.'|| CHR(13) || CHR(10) ||
'Buồng bệnh ẩn option BN vào trong khoảng.'|| CHR(13) || CHR(10) ||
'Danh sách y lệnh ẩn option Tất cả.'|| CHR(13) || CHR(10) ||
'Tài khoản quản trị hệ thống không bị ảnh hưởng.', '01280', ',HIS.Desktop.Plugins.HisTreatmentFile,HIS.Desktop.Plugins.BedRoomWithIn,HIS.Desktop.Plugins.ServiceReqList,'
FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM HIS_CONFIG WHERE KEY = 'MOS.HIS_TREATMENT.RESTRICT_SEARCH_OTHER_DEPARTMENT');

COMMIT;
