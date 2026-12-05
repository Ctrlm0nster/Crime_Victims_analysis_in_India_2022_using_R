library(shiny)
library(bslib)
library(ggplot2)
metric_labels <- c(cases_reported = "Reported cases", total_victims = "Victims",
                   child_percentage = "Child victim share (%)")
chart_theme <- function(compact = FALSE) {
    theme_minimal(base_size = if (compact) 10 else 12, base_family = "sans") +
        theme(
            panel.grid.minor = element_blank(), panel.grid.major.y = element_blank(),
            panel.grid.major.x = element_line(colour = "#DEDCD4", linewidth = 0.45),
            plot.background = element_rect(fill = "transparent", colour = NA),
            axis.text = element_text(colour = "#535A62"),
            axis.title.x = element_text(colour = "#535A62", margin = margin(t = 8)),
            axis.title.y = element_blank(),
            plot.margin = if (compact) margin(9, 9, 9, 3) else margin(14, 22, 12, 8)
        )
}

metric_item <- function(label, value) {
    div(class = "metric-box", tags$dt(label), tags$dd(value))
}

ui <- page_sidebar(
    title = div(
        class = "app-masthead",
        span(class = "app-brand", strong("NCRB"), span("India 2022")),
        tags$a(href = "https://ctrlm0nster.github.io/Crime_Victims_analysis_in_India_2022_using_R/",
               target = "_blank", rel = "noopener", "Read the report", icon("arrow-up-right-from-square"))
    ),
    window_title = "NCRB 2022 | Explore the data", lang = "en", fillable = FALSE,
    theme = bs_theme(version = 5, primary = "#344B85", secondary = "#535A62",
                     bg = "#FBFAF6", fg = "#20252D", base_font = c("Source Sans 3", "system-ui")),
    tags$head(tags$link(rel = "stylesheet", href = "typography.css"),
              tags$link(rel = "stylesheet", href = "style.css"),
              tags$script(src = "download.js")),
    sidebar = sidebar(
        title = h2(class = "filter-heading", "Filters"),
        width = 290, open = "desktop", resizable = FALSE, class = "filter-sidebar",
        gap = "1rem", padding = "1.45rem",
        selectInput("region", "Jurisdiction type", c("All jurisdictions", "States", "Union territories"),
                    selectize = FALSE),
        selectizeInput("states", "States and union territories", choices = sort(data$state_ut),
                       selected = sort(data$state_ut), multiple = TRUE,
                       options = list(plugins = list("remove_button"), maxItems = 36,
                                      placeholder = "Search a state or UT")),
        div(class = "filter-actions",
            actionButton("select_all", "Select all", class = "btn-sm btn-filter"),
            actionButton("clear", "Clear", class = "btn-sm btn-filter")),
        div(class = "filter-rule"),
        selectInput("metric", "Rank by", choices = stats::setNames(names(metric_labels), metric_labels)),
        sliderInput("top_n", "Jurisdictions in the ranking", min = 1, max = 36, value = 15, step = 1),
        div(class = "filter-rule"),
        p(class = "filter-help", "Filters apply to every tab and download. The ranking limit changes only the ranking chart."),
        actionButton("download", "Download selected data", icon = icon("download"),
                     class = "btn-primary download-button")
    ),
    tags$header(
        class = "app-intro",
        h1("Reported cases & victim profiles"),
        p("Cases and victims are different measures. These figures describe reporting, and should not be read as safety rankings.")
    ),
    uiOutput("selection_note"),
    uiOutput("metrics"),
    navset_card_underline(
        nav_panel("Compare jurisdictions", uiOutput("ranking_ui"),
                  p(class = "chart-note", "Each label shows the value plotted. Child victim shares use all victims as the denominator.")),
        nav_panel("Age profile", div(class = "chart-heading",
                                     h2("Victim ages in your selection"),
                                     checkboxInput("proportions", "Show percentage of selected victims", FALSE)),
                  plotOutput("ages", height = "360px"),
                  p(class = "chart-note", "Age intervals include the lower bound and exclude the upper bound; 60+ includes everyone aged 60 or older."),
                  uiOutput("age_values")),
        nav_panel("Data table", div(class = "table-search", icon("magnifying-glass"),
                                     textInput("search", "Find a jurisdiction in the table", placeholder = "e.g. Rajasthan")),
                  div(class = "table-responsive", tabindex = "0", role = "region",
                      `aria-label` = "Selected jurisdiction records", tableOutput("table")),
                  p(class = "chart-note", "Table search narrows this table only. The download includes all jurisdictions selected in the sidebar.")),
        nav_panel("Read the data", div(class = "reading-grid",
                  tags$article(class = "reading-card", h3("What the numbers mean"),
                      tags$ul(tags$li("Reported cases and victims can differ because a case can involve multiple victims."),
                              tags$li("Children are victims under 18; adults are 18 and older."),
                              tags$li("Child share = child victims / all victims in the selection. It is not a population rate."),
                              tags$li("State, UT, and national summary rows are excluded to avoid double counting."))),
                  tags$article(class = "reading-card", h3("Interpretation"),
                      p("Population size, reporting practices, and administrative differences affect counts. Small totals can produce large percentages. Reported records do not measure the full incidence of sexual violence."),
                      p("Population-based rates are intentionally absent from this app: the supplied census table uses 2011 populations and cannot resolve several 2022 boundaries."),
                      p(class = "source-note", "Source: NCRB, ",
                        tags$a(href = "https://www.data.gov.in/resource/stateut-wise-number-women-and-girls-victims-rape-during-2022",
                               target = "_blank", rel = "noopener", "State/UT-wise Number of Women and Girls Victims of Rape during 2022"),
                        ". Clarifications from Nagaland were pending in the source notes."))))
    ),
    tags$footer(class = "app-footer",
                span("NCRB 2022 · 36 validated jurisdiction records"),
                span("Local data · No API key required"))
)

ui <- htmltools::tagQuery(ui)$
    find(".collapse-toggle")$
    removeAttrs("title")$
    addAttrs(title = "Filters", `aria-label` = "Filters")$
    append(span(class = "mobile-filter-label", "Filters"))$
    allTags()

server <- function(input, output, session) {
    observeEvent(input$select_all, updateSelectizeInput(session, "states", selected = sort(data$state_ut)))
    observeEvent(input$clear, updateSelectizeInput(session, "states", selected = character()))
    selected <- reactive(app_filter(data, input$states, input$region))
    metrics <- reactive(app_metrics(selected()))
    ranking <- reactive({ req(input$metric, input$top_n); app_ranking(selected(), input$metric, input$top_n) })
    ages <- reactive(app_age_profile(selected(), isTRUE(input$proportions)))
    table_data <- reactive({
        current <- app_export(selected())
        search <- if (is.null(input$search)) "" else trimws(input$search)
        if (nzchar(search))
            current <- dplyr::filter(current, grepl(tolower(search), tolower(state_ut), fixed = TRUE))
        current
    })
    output$selection_note <- renderUI({
        n <- nrow(selected())
        div(class = if (n == 0) "selection-note selection-empty" else "selection-note",
            role = "status",
            if (n == 0) "No matching jurisdictions. Select at least one state/UT, or change the jurisdiction type."
            else sprintf("Showing %d of 36 jurisdictions. Totals below apply to this selection.", n))
    })
    output$metrics <- renderUI({
        m <- metrics()
        tags$dl(class = "metric-grid", `aria-label` = "Selection totals",
            metric_item("Reported cases", scales::comma(m$cases)),
            metric_item("All victims", scales::comma(m$victims)),
            metric_item("Child victims", scales::comma(m$children)),
            metric_item("Child victim share", if (is.na(m$child_share)) "Unavailable" else sprintf("%.2f%%", m$child_share)))
    })
    output$ranking_ui <- renderUI({
        n <- nrow(ranking())
        tagList(
            div(class = "chart-heading",
                h2(metric_labels[[input$metric]]),
                if (n > 0) p(sprintf("Top %d of %d selected jurisdictions", n, nrow(selected())))),
            plotOutput("ranking", height = paste0(max(170, 25 * n + 70), "px"))
        )
    })
    output$ranking <- renderPlot({
        validate(need(nrow(ranking()) > 0, "Choose at least one jurisdiction to see a ranking."))
        metric <- input$metric
        compact <- isTRUE(session$clientData$output_ranking_width < 560)
        percentage <- metric == "child_percentage"
        format_value <- if (percentage) scales::label_percent(scale = 1, accuracy = 0.1) else scales::label_comma()
        ranking() |>
            dplyr::mutate(state_ut = factor(state_ut, levels = rev(state_ut))) |>
            ggplot(aes(.data[[metric]], state_ut)) +
            geom_col(fill = "#344B85", width = 0.62) +
            geom_text(aes(label = format_value(.data[[metric]])), hjust = -0.15,
                      size = if (compact) 2.8 else 3.4, colour = "#20252D") +
            scale_y_discrete(labels = scales::label_wrap(if (compact) 19 else 32)) +
            scale_x_continuous(expand = expansion(mult = c(0, if (compact) 0.44 else 0.22)),
                               breaks = scales::breaks_extended(if (compact) 3 else 5),
                               labels = if (percentage) scales::label_percent(scale = 1) else scales::label_comma()) +
            labs(x = metric_labels[[metric]]) + chart_theme(compact)
    }, res = 100, bg = "transparent",
    alt = reactive(paste("Ranking of selected states and union territories by", metric_labels[[input$metric]])))
    output$ages <- renderPlot({
        validate(need(sum(selected()$total_victims) > 0, "Choose a selection with recorded victims to see the age profile."))
        compact <- isTRUE(session$clientData$output_ages_width < 560)
        proportions <- isTRUE(input$proportions)
        format_value <- if (proportions) scales::label_percent(scale = 1, accuracy = 0.1) else scales::label_comma()
        ages() |>
            dplyr::mutate(age_group = factor(age_group, levels = rev(age_labels)),
                          group = ifelse(as.character(age_group) %in% age_labels[1:4], "Children", "Adults")) |>
            ggplot(aes(value, age_group, fill = group)) + geom_col(width = 0.65, show.legend = FALSE) +
            geom_text(aes(label = format_value(value)), hjust = -0.15,
                      size = if (compact) 2.8 else 3.5, colour = "#20252D") +
            scale_fill_manual(values = c("Children" = "#A24B30", "Adults" = "#344B85")) +
            scale_x_continuous(expand = expansion(mult = c(0, if (compact) 0.32 else 0.2)),
                               breaks = scales::breaks_extended(if (compact) 3 else 5),
                               labels = if (proportions) scales::label_percent(scale = 1) else scales::label_comma()) +
            labs(x = if (proportions) "Percentage of selected victims" else "Victims") +
            chart_theme(compact)
    }, res = 100, bg = "transparent",
    alt = "Age distribution of victims in the selected jurisdictions. A table below gives each age group's count and share.")
    output$age_values <- renderUI({
        values <- ages()
        req(sum(values$count) > 0)
        counts <- scales::comma(values$count, accuracy = 1)
        shares <- sprintf("%.2f%%", values$share)
        tags$table(class = "table age-values",
            tags$caption("Victim counts and shares by age group"),
            tags$thead(tags$tr(tags$th(scope = "col", "Age group"),
                               tags$th(scope = "col", "Victims"),
                               tags$th(scope = "col", "Share of selected victims"))),
            tags$tbody(lapply(seq_len(nrow(values)), function(i) {
                tags$tr(tags$th(scope = "row", as.character(values$age_group[i])),
                        tags$td(counts[i]), tags$td(shares[i]))
            }))
        )
    })
    output$table <- renderTable({
        validate(need(nrow(table_data()) > 0, "No jurisdictions match the current selection and table search."))
        table_data() |>
            dplyr::transmute(`State / UT` = state_ut, Cases = cases_reported, Victims = total_victims,
                              Children = total_child_victims, Adults = total_women_victims,
                              `Child share (%)` = round(child_percentage, 2))
    }, striped = TRUE, hover = TRUE, bordered = FALSE, spacing = "s", digits = 2)
    observeEvent(input$download, {
        session$sendCustomMessage("download-csv", list(
            filename = "ncrb-2022-selected-jurisdictions.csv",
            csv = readr::format_csv(app_export(selected()))
        ))
    })
}

shinyApp(ui, server)
