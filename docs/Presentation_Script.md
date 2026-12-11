# Kịch bản thuyết trình – Trạm phân loại theo chiều cao (Nhóm 10)

**Thời lượng:** khoảng 15–18 phút (mỗi người ~3 phút) + hỏi đáp.
**Thứ tự** đi theo đường đi của tín hiệu: mô hình → PLC đọc mô hình → PLC xử lý → PLC gửi lên HMI → HMI cho người vận hành.

| Phần | Người trình bày | Nội dung | Thời gian |
|---|---|---|---|
| 1 | Thành viên 1 | Mô hình Factory I/O | 3 phút |
| 2 | Thành viên 2 | Kết nối PLC ↔ Factory I/O | 3 phút |
| 3 | Thành viên 3 | Chương trình PLC | 4 phút |
| 4 | Thành viên 4 | Kết nối PLC ↔ HMI | 3 phút |
| 5 | Thành viên 5 | Giao diện HMI + chạy thử | 4 phút |

**Chuẩn bị trước khi lên:** PLCSIM đang RUN, HMI đang mô phỏng (đèn PLC xanh), Factory I/O
đã mở cảnh và kết nối driver nhưng **chưa** bấm Khởi động. Tắt Opera / chương trình khác cho
đủ RAM. Mở sẵn TIA Portal ở khối `Block_1` và `DB_HMI_IF`.

---

## Mở đầu (Thành viên 1, 30 giây)

> Kính chào thầy/cô và các bạn. Nhóm 10 xin trình bày đề tài **trạm phân loại sản phẩm theo
> chiều cao**, dùng PLC S7-1200 mô phỏng bằng PLCSIM, màn hình WinCC Unified và mô hình
> Factory I/O. Bài gồm 5 phần: mô hình, kết nối PLC với mô hình, chương trình PLC, kết nối PLC
> với HMI và cuối cùng là giao diện HMI kèm chạy thử.

---

## Phần 1 – Mô hình Factory I/O (Thành viên 1)

**Trên màn hình:** cảnh Factory I/O, xoay camera dọc dây chuyền.

> Đây là mô hình nhóm tự dựng trong Factory I/O. Dây chuyền đi theo thứ tự:
>
> 1. **Máy cấp (Emitter)** tạo thùng đặt trên **pallet**. Có hai loại thùng: thùng nhỏ và thùng lớn.
>    Nhóm đặt pallet dưới thùng vì thùng nhỏ hay bị kẹt trên bàn xoay.
> 2. **Băng tải 6 m** đưa thùng đi qua **mảng cảm biến quang (Light Array)**. Cảm biến này trả về
>    một **giá trị số** tỉ lệ với chiều cao vật chắn tia. Nhóm đo thực tế: pallet ≈ 128, thùng nhỏ
>    trên pallet ≈ 224, thùng lớn = 240.
> 3. **Băng tải 2 m cấp** đưa thùng lên **bàn xoay (Turntable)**. Bàn xoay có con lăn chạy hai chiều,
>    lệnh xoay 90° và ba cảm biến: cuối bàn, vị trí 0° và vị trí 90°.
> 4. Bàn xoay đưa thùng ra **một trong ba cửa**: đi thẳng, cửa trên, cửa dưới. Mỗi cửa là một băng
>    tải 2 m, cuối có **Remover** xóa thùng.
>
> Máy cấp và các Remover được **ép luôn bật (Force)** vì chúng không do PLC điều khiển.
> Tất cả cơ cấu còn lại (5 băng tải, con lăn, xoay) đều do PLC điều khiển.

**Chuyển ý:**
> Để PLC điều khiển được mô hình này, cần nối các cảm biến và cơ cấu với địa chỉ của PLC –
> mời bạn [Thành viên 2].

---

## Phần 2 – Kết nối PLC ↔ Factory I/O (Thành viên 2)

**Trên màn hình:** cửa sổ PLCSIM, rồi Factory I/O → File → Drivers.

> PLC là **CPU 1214C** chạy trong **S7-PLCSIM V21** (instance địa chỉ 192.168.0.1). Trong TIA
> Portal bật *Support simulation during block compilation* rồi tải chương trình xuống PLCSIM
> bằng nút **Start simulation**.
>
> Factory I/O dùng driver **Siemens S7-PLCSIM**. Driver đọc ngõ ra Q của PLC để điều khiển cơ cấu
> và ghi cảm biến vào ngõ vào I của PLC. Bảng gán tín hiệu:

| Factory I/O | PLC | Tên tag |
|---|---|---|
| Cảm biến cuối bàn / 90° / 0° | `%I0.0` / `%I0.1` / `%I0.2` | `Back_Limit`, `Limit_90`, `Limit_0` |
| Mảng quang (giá trị) | `%ID30` (DInt) | `Height_Sensor` |
| Con lăn (+) / (−) | `%Q0.0` / `%Q0.1` | `Roll_Minus`, `Roll_Plus` |
| Xoay bàn | `%Q0.2` | `Turn` |
| Băng 2 m cấp / thẳng / trên / dưới | `%Q0.5` … `%Q1.0` | `Conv0` … `Conv3` |
| Băng 6 m | `%Q1.1` | `Conv6m` |

> Hai điểm đáng chú ý:
> * Cảm biến chiều cao là **giá trị số 32 bit**, nên gán vào double word `%ID30`, không phải một bit.
> * Hai chiều con lăn được **đổi chéo có chủ ý** (Roll (+) vào `%Q0.0`) cho khớp với chiều đưa thùng
>   lên bàn xoay trong cảnh này.
>
> Thứ tự khởi động: PLCSIM RUN → kết nối driver trong Factory I/O → Play.

**Chuyển ý:**
> Khi đã có tín hiệu vào ra, phần quan trọng nhất là chương trình xử lý – mời bạn [Thành viên 3].

---

## Phần 3 – Chương trình PLC (Thành viên 3)

**Trên màn hình:** TIA Portal, mở `Block_1`, sau đó `Sorting_Main`.

> Chương trình viết bằng **SCL** và chia làm 3 khối chính.
>
> **1. `Block_1` – chuỗi phân loại (máy trạng thái):**
>
> | Bước | Việc làm |
> |---|---|
> | 0 – Chờ vật | Băng 6 m chạy đến khi mảng quang thấy vật |
> | 1 – Đo | Thùng chạy qua tia, PLC **giữ giá trị lớn nhất**. Khi cảm biến về 0 thì dừng băng 6 m |
> | 2 – Đưa lên bàn | Băng cấp + con lăn kéo thùng tới cảm biến cuối bàn |
> | 4 – Xuất thẳng | Con lăn đẩy thùng ra cửa thẳng |
> | 5 – Xoay 90° → 6 – Xuất cửa bên → 7 – Trả bàn về 0° | Cho cửa trên / cửa dưới |
> | 99 – Lỗi | Tắt hết, chờ đặt lại |
>
> * **Cách đo:** pallet luôn đi qua tia trước nhưng thấp hơn thùng, nên lấy **giá trị lớn nhất trừ
>   chiều cao pallet**: `chiều cao thùng = đỉnh − 128`. ≤ 0 là loại, ≤ 101 là thùng thấp
>   (≈ 96), còn lại là thùng cao (= 112).
> * **Cửa ra** của mỗi loại lấy từ **công thức**, nên đổi cửa không cần sửa chương trình.
> * **Băng ra** chỉ chạy khi có thùng đi về phía nó, từ lúc con lăn đẩy ra đến 6 s sau (timer TOF),
>   chứ không chạy liên tục.
> * **Giám sát lỗi:** mỗi bước chờ cảm biến có thời gian tối đa 15 s; quá thời gian là báo lỗi
>   101–104 theo đúng chỗ bị kẹt.
>
> **2. `FB_Supervisor` – trạng thái máy:** DỪNG, ĐANG CHẠY, DỪNG SAU VẬT NÀY, HOÀN TẤT MẺ, LỖI,
> DỪNG KHẨN. Khối này xử lý lệnh từ HMI, đếm sản phẩm, mục tiêu mẻ, chế độ tự động / thủ công và
> 5 công thức lưu trong `DB_Recipe` (vùng nhớ **RETAIN**, không mất khi mất điện).
>
> **3. `Sorting_Main` – chọn ai được điều khiển ngõ ra**, theo thứ tự ưu tiên:
> dừng khẩn (tắt hết) → chế độ thủ công (theo nút trên HMI, khóa chéo hai chiều con lăn)
> → chuỗi tự động. OB1 chỉ gọi đúng khối này.
>
> Một bài học khi làm: trên S7-1200, đọc `.Q` của timer sẽ cập nhật timer, nên kiểu viết timer tự
> reset `IN := NOT t.Q` không bao giờ chạy. Nhóm phải chốt `Q` vào một bit trung gian.

**Chuyển ý:**
> PLC chạy được rồi, nhưng người vận hành cần ra lệnh và theo dõi qua HMI. Cách PLC và HMI trao
> đổi dữ liệu do bạn [Thành viên 4] trình bày.

---

## Phần 4 – Kết nối PLC ↔ HMI (Thành viên 4)

**Trên màn hình:** TIA → Devices & networks (đường PROFINET), rồi mở `DB_HMI_IF` ở chế độ Monitor.

> HMI là màn hình **MTP1000 Unified Comfort**, nối với PLC qua **PROFINET** bằng kết nối
> `HMI_Connection_1`.
>
> **Toàn bộ dữ liệu đi qua một khối `DB_HMI_IF`**, chia hai chiều theo quy ước công nghiệp:
> * `HmiToPlc` – **chỉ HMI ghi**: lệnh, thông số yêu cầu, nút bấm tay.
> * `PlcToHmi` – **chỉ PLC ghi**: trạng thái, giá trị đang dùng, bộ đếm, bit cảnh báo.
>
> Tên biến có tiền tố cho biết vai trò: `Cmd_` lệnh, `Par_` thông số yêu cầu, `Act_` giá trị đang
> dùng, `Ack_` xác nhận, `Sts_` trạng thái, `Cnt_` bộ đếm, `Alm_` cảnh báo, `Hb_` nhịp tim.
> **Mỗi thứ HMI gửi đều có một phản hồi của PLC**, ví dụ `Par_ShortMax` → `Act_ShortMax`.
>
> **Bắt tay lệnh bằng số thứ tự:**
> 1. HMI chỉ gửi khi không còn lệnh chờ (`Ack_ReqId = Cmd_ReqId`).
> 2. HMI ghi mã lệnh `Cmd_Code`, **sau cùng** tăng `Cmd_ReqId`.
> 3. PLC thấy số khác thì thực hiện **đúng một lần**, ghi kết quả `Ack_Result` (nhận / từ chối và lý do)
>    rồi **sau cùng** trả `Ack_ReqId`.
> 4. HMI hiển thị kết quả; quá 3 s không trả lời thì báo 108.
>
> Nhờ vậy lệnh không bao giờ bị chạy hai lần, và PLC luôn là bên quyết định: lệnh sai trạng thái
> máy sẽ bị từ chối kèm lý do.
>
> **Nhịp tim hai chiều:** HMI tăng `Hb_Hmi` mỗi giây, PLC tăng `Hb_Plc` mỗi giây. Mất nhịp tim là có
> cảnh báo 107 và các nút lệnh bị khóa.
>
> Riêng **nút dừng khẩn** là một bit ghi thẳng, không qua bắt tay, để tác động ngay. Nhóm lưu ý đây
> chỉ là nút mô phỏng cho bài học; dừng khẩn thật phải là mạch cứng an toàn.
>
> **[Demo]** Trong bảng Monitor, chỉ cho thầy/cô `Hb_Plc` và `Hb_Hmi` đang tăng mỗi giây.

**Chuyển ý:**
> Các dữ liệu này được trình bày thành giao diện cho người vận hành – mời bạn [Thành viên 5].

---

## Phần 5 – Giao diện HMI và chạy thử (Thành viên 5)

**Trên màn hình:** trình duyệt HMI (`https://localhost/WebRH`) cạnh Factory I/O.

> Giao diện có một **khung cố định**: tiêu đề, **thanh trạng thái** (trạng thái máy, bước hiện tại,
> phản hồi lệnh, bộ đếm, các nút Khởi động – Dừng – DỪNG KHẨN – Đặt lại, đèn kết nối PLC) và dòng
> cảnh báo. Ở trang nào người vận hành cũng thấy máy đang ra sao và dừng được máy.
> Bên phải là bảng điều hướng 6 trang. Toàn bộ màn hình được sinh tự động bằng script TIA Openness.

**Demo theo thứ tự (vừa làm vừa nói):**

1. **TỔNG QUAN** → bấm **Khởi động**.
   > Thanh trạng thái chuyển ĐANG CHẠY. Sơ đồ cho thấy băng tải đang chạy màu xanh, ô vuông là thùng:
   > vàng khi đang đo, rồi xanh dương (thấp) hoặc cam (cao) và chạy tới đúng cửa.
2. **ĐỒ THỊ.**
   > Vùng trên là số thùng cao, thấp, loại và số lần sự cố. Vùng dưới là chiều cao từng thùng: khoảng 96
   > là thùng thấp, 112 là thùng cao.
3. Bấm **DỪNG KHẨN**.
   > Mọi thứ dừng ngay, báo DỪNG KHẨN CẤP và cảnh báo 105. Nút Đặt lại bị khóa đến khi nhả nút dừng khẩn.
   > Nhả nút rồi bấm Đặt lại thì máy về trạng thái DỪNG.
4. **CẢNH BÁO.**
   > Mỗi lỗi có nội dung và hướng xử lý. Bảng cảnh báo dùng lớp và cột tiếng Việt.
5. **ĐIỀU KHIỂN** → **Thủ công**, bật / tắt vài cơ cấu.
   > Nút xanh là yêu cầu của HMI, đèn tròn là ngõ ra thật của PLC. Con lăn hai chiều không bật được
   > cùng lúc. Chế độ này dùng để lấy vật kẹt ra sau sự cố.
6. **CÔNG THỨC.**
   > Đổi cửa ra của thùng cao sang Thẳng → Áp dụng. Lưu thành công thức số 2 có tên. Công thức nằm trong
   > PLC nên tắt HMI cũng không mất. Quay lại Tự động, Khởi động: thùng cao giờ đi thẳng.
7. **THÔNG TIN**: giới thiệu dự án và thành viên nhóm.

**Kết thúc:**
> Tóm lại, nhóm đã xây dựng trạm phân loại hoàn chỉnh: đo và phân loại theo chiều cao, cửa ra
> theo công thức, chế độ thủ công, dừng khẩn mô phỏng, giao tiếp PLC – HMI có bắt tay và nhịp tim,
> giao diện theo chuẩn với cảnh báo và đồ thị. Cảm ơn thầy/cô và các bạn đã lắng nghe, nhóm sẵn sàng
> nhận câu hỏi.

---

## Chuẩn bị hỏi đáp

| Câu hỏi có thể gặp | Ai trả lời | Gợi ý trả lời |
|---|---|---|
| Vì sao lấy giá trị lớn nhất mà không lấy giá trị đầu tiên? | 3 | Pallet đi qua tia trước và thấp hơn thùng; giá trị lớn nhất mới là thùng |
| Tại sao địa chỉ cảm biến chiều cao là `%ID30`? | 2 | Giá trị là số nguyên 32 bit (DInt), cần một double word |
| Nếu thùng kẹt trên bàn xoay thì sao? | 3 | Quá 15 s báo lỗi 101/102/103, tắt hết ngõ ra; lấy vật ra ở chế độ Thủ công rồi Đặt lại |
| Vì sao không cho HMI ghi thẳng vào ngõ ra? | 4 | PLC phải kiểm tra trạng thái máy; lệnh qua bắt tay có phản hồi và chỉ chạy một lần |
| Nếu mất kết nối HMI thì máy có dừng không? | 4 | Không; có cảnh báo 107. HMI không phải thiết bị an toàn, dừng khẩn thật phải nối cứng |
| Công thức lưu ở đâu? | 4 / 5 | Trong PLC, `DB_Recipe`, vùng RETAIN; HMI chỉ đọc và gửi lệnh lưu / tải |
| Làm sao đổi ngưỡng phân loại? | 5 | Trang CÔNG THỨC → nhập → Áp dụng; PLC kiểm tra (ngưỡng cao > ngưỡng thấp) rồi mới dùng |
| Màn hình được vẽ thế nào? | 5 | Sinh bằng script TIA Openness (`build_hmi.ps1`), nên dựng lại giống hệt bất cứ lúc nào |
| Dừng khẩn hoạt động thế nào? | 3 / 4 | Bit chốt từ HMI; PLC chuyển trạng thái ESTOP, tắt hết ngõ ra, reset chuỗi; chỉ Đặt lại được sau khi nhả |
