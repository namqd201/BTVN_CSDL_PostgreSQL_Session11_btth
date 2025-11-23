
CREATE TABLE tai_khoan (
    id VARCHAR(10) PRIMARY KEY,
    ten_tai_khoan VARCHAR(100) NOT NULL,
    so_du DECIMAL(15,2) NOT NULL DEFAULT 0,
    trang_thai VARCHAR(20) DEFAULT 'ACTIVE',
    ngay_tao TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);


CREATE TABLE giao_dich (
    id SERIAL PRIMARY KEY,
    tai_khoan_nguoi_gui VARCHAR(10) REFERENCES tai_khoan(id), -- Thêm REFERENCES
    tai_khoan_nguoi_nhan VARCHAR(10) REFERENCES tai_khoan(id), -- Thêm REFERENCES
    so_tien DECIMAL(15,2),
    loai_giao_dich VARCHAR(50),
    thoi_gian TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    trang_thai VARCHAR(20),
    mo_ta TEXT
);


CREATE TABLE ve_phim (
    id SERIAL PRIMARY KEY,
    suat_chieu_id VARCHAR(10) UNIQUE, -- Thêm UNIQUE để dễ truy vấn
    ten_phim VARCHAR(100),
    so_luong_con INT NOT NULL,
    gia_ve DECIMAL(10,2),
    ngay_chieu DATE
);


INSERT INTO tai_khoan (id, ten_tai_khoan, so_du, trang_thai) VALUES 
('TK001', 'Nguyen Van A', 5000000, 'ACTIVE'),
('TK002', 'Tran Thi B', 3000000, 'ACTIVE'),
('TK003', 'Le Van C', 1000000, 'LOCKED'),
('TK004', 'Pham Thi D', 2000000, 'ACTIVE'),
('TK005', 'Bank Fee Account', 0, 'ACTIVE')
ON CONFLICT (id) DO UPDATE SET so_du = EXCLUDED.so_du, trang_thai = EXCLUDED.trang_thai;
 
INSERT INTO ve_phim (suat_chieu_id, ten_phim, so_luong_con, gia_ve, ngay_chieu) VALUES 
('SC001', 'Avengers: Endgame', 5, 80000, '2024-01-15'),
('SC002', 'Spider-Man: No Way Home', 3, 75000, '2024-01-16'),
('SC003', 'The Batman', 1, 85000, '2024-01-17')
ON CONFLICT (suat_chieu_id) DO UPDATE SET so_luong_con = EXCLUDED.so_luong_con, gia_ve = EXCLUDED.gia_ve;

SELECT id, so_du FROM tai_khoan WHERE id IN ('TK001', 'TK002');

UPDATE tai_khoan SET so_du = so_du - 1000000 WHERE id = 'TK001';

SELECT id, so_du FROM tai_khoan WHERE id IN ('TK001', 'TK002');

UPDATE tai_khoan SET so_du = 5000000 WHERE id = 'TK001';
UPDATE tai_khoan SET so_du = 3000000 WHERE id = 'TK002';

BEGIN;

DO $$
DECLARE
    v_amount DECIMAL := 1000000.00;
    v_tk_gui VARCHAR(10) := 'TK001';
    v_tk_nhan VARCHAR(10) := 'TK002';
    v_so_du DECIMAL;
BEGIN
    SELECT so_du INTO v_so_du
    FROM tai_khoan
    WHERE id = v_tk_gui FOR UPDATE;

    IF v_so_du < v_amount THEN
        RAISE EXCEPTION 'Số dư không đủ';
    END IF;

    UPDATE tai_khoan SET so_du = so_du - v_amount WHERE id = v_tk_gui;

    UPDATE tai_khoan SET so_du = so_du + v_amount WHERE id = v_tk_nhan;

    COMMIT;
    RAISE NOTICE 'Chuyển khoản thành công, đã COMMIT.';

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE NOTICE 'Chuyển khoản thất bại. Đã ROLLBACK toàn bộ giao dịch. Lỗi: %', SQLERRM;
END $$;


CREATE OR REPLACE FUNCTION chuyen_khoan_an_toan(
    p_tk_nguoi_gui VARCHAR(10),
    p_tk_nguoi_nhan VARCHAR(10), 
    p_so_tien DECIMAL
) RETURNS VARCHAR 
LANGUAGE plpgsql
AS $$
DECLARE
    v_so_du_gui DECIMAL;
    v_trang_thai_gui VARCHAR(20);
    v_trang_thai_nhan VARCHAR(20);
    v_trans_id INT;
BEGIN
    -- BẮT ĐẦU TRANSACTION ngầm định trong PL/pgSQL function
    
    -- 1. Khóa và kiểm tra tài khoản gửi (FOR UPDATE)
    SELECT so_du, trang_thai INTO v_so_du_gui, v_trang_thai_gui
    FROM tai_khoan
    WHERE id = p_tk_nguoi_gui FOR UPDATE;
    
    -- Kiểm tra tài khoản nguồn có tồn tại
    IF NOT FOUND THEN
        RETURN 'LỖI: Tài khoản gửi không tồn tại.';
    END IF;
    
    -- Kiểm tra trạng thái tài khoản gửi
    IF v_trang_thai_gui <> 'ACTIVE' THEN
        RETURN 'LỖI: Tài khoản gửi đang ở trạng thái ' || v_trang_thai_gui || '.';
    END IF;
    
    -- Kiểm tra số dư
    IF v_so_du_gui < p_so_tien OR p_so_tien <= 0 THEN
        RETURN 'LỖI: Số dư không đủ hoặc số tiền giao dịch không hợp lệ.';
    END IF;
    
    -- 2. Khóa và kiểm tra tài khoản nhận (FOR UPDATE)
    SELECT trang_thai INTO v_trang_thai_nhan
    FROM tai_khoan
    WHERE id = p_tk_nguoi_nhan FOR UPDATE;
    
    -- Kiểm tra tài khoản nhận có tồn tại
    IF NOT FOUND THEN
        RETURN 'LỖI: Tài khoản nhận không tồn tại.';
    END IF;

    -- Kiểm tra trạng thái tài khoản nhận
    IF v_trang_thai_nhan <> 'ACTIVE' THEN
        RETURN 'LỖI: Tài khoản nhận đang ở trạng thái ' || v_trang_thai_nhan || '.';
    END IF;
    
    -- 3. Cập nhật số dư
    
    -- Trừ tiền
    UPDATE tai_khoan SET so_du = so_du - p_so_tien WHERE id = p_tk_nguoi_gui;
    
    -- Cộng tiền
    UPDATE tai_khoan SET so_du = so_du + p_so_tien WHERE id = p_tk_nguoi_nhan;
    
    -- 4. Ghi log giao dịch
    INSERT INTO giao_dich (tai_khoan_nguoi_gui, tai_khoan_nguoi_nhan, so_tien, loai_giao_dich, trang_thai, mo_ta)
    VALUES (p_tk_nguoi_gui, p_tk_nguoi_nhan, p_so_tien, 'CHUYEN_KHOAN', 'COMPLETED', 'Chuyển khoản thành công')
    RETURNING id INTO v_trans_id;
    
    -- Nếu thành công, tự động COMMIT khi kết thúc function
    RETURN 'THÀNH CÔNG: Giao dịch ' || v_trans_id || ' đã hoàn tất.';

EXCEPTION
    WHEN OTHERS THEN
        -- Nếu có lỗi, tự động ROLLBACK toàn bộ transaction
        RETURN 'THẤT BẠI: Giao dịch không hoàn tất. Đã ROLLBACK. Lỗi: ' || SQLERRM;
END;
$$;